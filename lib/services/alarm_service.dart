import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:isar/isar.dart';
import '../models/alarm.dart';
import '../models/alarm_stats.dart';
import 'log.dart';

class AlarmService {
  static const MethodChannel _channel = MethodChannel('com.rise.app.alarm');
  static Isar? _isar;
  
  static Future<void> initialize(Isar isar) async {
    _isar = isar;
    
    // Set up method call handler for native → Flutter communication
    _channel.setMethodCallHandler(_handleMethodCall);
  }
  
  /// Schedule an alarm using native Android AlarmManager.
  ///
  /// [after] selects the reference instant for repeating alarms. It defaults
  /// to now; passing the occurrence that just fired lets the next occurrence
  /// skip the one that already rang (important when a smart alarm fires early,
  /// before the nominal time).
  /// Schedule [alarm] with the OS and persist it.
  ///
  /// Returns true when the alarm was actually armed. A one-time alarm is never
  /// armed in the past (#7). If the OS refuses - e.g. the exact-alarm permission
  /// was denied - the enabled state is rolled back and false is returned, so the
  /// list never shows an alarm that was never scheduled (#5, #6). This does not
  /// throw, so batch callers (boot reschedule, re-arm) keep going.
  static Future<bool> scheduleAlarm(Alarm alarm, {DateTime? after}) async {
    if (_isar == null) throw Exception('AlarmService not initialized');

    // Resolve the trigger before persisting so a one-time alarm is never armed
    // in the past: AlarmManager.setAlarmClock would fire it the instant it is
    // scheduled, ringing the app the moment the user saves (#7).
    final triggerTime = alarm.repeatDays.isEmpty
        ? nextOneTimeTrigger(alarm.time)
        : after == null
            ? calculateNextAlarmTime(alarm)
            : nextRepeatTime(alarm, after);

    // Keep the stored time at the trigger we actually arm, so the alarm list
    // and a later boot reschedule agree with the native schedule.
    if (alarm.repeatDays.isEmpty &&
        !triggerTime.isAtSameMomentAs(alarm.time)) {
      alarm.time = triggerTime;
    }

    // Persist first so a new alarm has an id the native side can reference.
    await _isar!.writeTxn(() async {
      await _isar!.alarms.put(alarm);
    });

    // Schedule via native code and ask whether it actually armed the alarm.
    bool scheduled = false;
    try {
      final result = await _channel.invokeMethod<bool>('scheduleAlarm', {
        'alarmId': alarm.id,
        'triggerTime': triggerTime.millisecondsSinceEpoch,
        'missionType': alarm.missionType.name,
        'difficulty': alarm.missionDifficulty,
        'gentleEnabled': alarm.gentleWakeEnabled,
        'gentleDurationMs': alarm.gentleWakeDurationSeconds * 1000,
        'smartAlarmEnabled': alarm.smartAlarmEnabled,
        'smartAlarmWindowMinutes': alarm.smartAlarmWindowMinutes,
      });
      scheduled = result == true;
    } catch (e) {
      logError('❌ Error scheduling alarm: $e');
    }

    if (!scheduled) {
      // The OS did not arm this alarm. Roll the enabled state back so the list
      // never shows an alarm that was never scheduled (#5, #6).
      logError('❌ Alarm ${alarm.id} was not armed; disabling it');
      alarm.isEnabled = false;
      try {
        await _isar!.writeTxn(() async {
          await _isar!.alarms.put(alarm);
        });
      } catch (_) {
        // Best-effort rollback; the in-memory state is already corrected.
      }
      return false;
    }

    logDebug('✅ Alarm ${alarm.id} scheduled for ${alarm.timeString}');
    return true;
  }
  
  /// Cancel the native alarm.
  ///
  /// Returns true when the OS confirmed the cancel and false when it failed, so
  /// callers never persist a state the native side does not match (#163).
  static Future<bool> cancelAlarm(int alarmId) async {
    try {
      await _channel.invokeMethod('cancelAlarm', {'alarmId': alarmId});
      logDebug('🔕 Alarm $alarmId cancelled');
      return true;
    } catch (e) {
      logError('❌ Error cancelling alarm: $e');
      return false;
    }
  }
  
  /// Update alarm enabled state.
  ///
  /// Returns false when the change could not be applied, leaving the stored
  /// state untouched. Disabling only persists once the native cancel succeeds,
  /// so the list never shows an alarm off while it is still armed and will ring
  /// (#163). Enabling defers to [scheduleAlarm], which rolls back on its own.
  static Future<bool> toggleAlarm(Alarm alarm) async {
    if (alarm.isEnabled) {
      // Turning off: cancel natively first, persist only on success.
      final cancelled = await cancelAlarm(alarm.id);
      if (!cancelled) {
        logError('❌ Alarm ${alarm.id} left enabled: native cancel failed');
        return false;
      }
      alarm.isEnabled = false;
      await _isar!.writeTxn(() async {
        await _isar!.alarms.put(alarm);
      });
      return true;
    }

    // Turning on.
    alarm.isEnabled = true;
    final scheduled = await scheduleAlarm(alarm);
    if (!scheduled) {
      // scheduleAlarm already rolled isEnabled back to false and persisted it.
      return false;
    }
    return true;
  }
  
  /// Delete an alarm completely
  static Future<void> deleteAlarm(Alarm alarm) async {
    await cancelAlarm(alarm.id);

    await _isar!.writeTxn(() async {
      await _isar!.alarms.delete(alarm.id);
      // Remove this alarm's stats in the same transaction so the stats screens
      // do not keep counting a deleted alarm in totals, streaks and averages
      // (#162).
      await _isar!.alarmStats
          .filter()
          .alarmIdEqualTo(alarm.id)
          .deleteAll();
    });
  }
  
  /// Re-arm an alarm after it has been dismissed.
  ///
  /// The native schedule is one-shot: AlarmManager delivers the trigger once
  /// and forgets it. A repeating alarm therefore has to be scheduled for its
  /// next occurrence here, or it rings once and never again. A one-time alarm
  /// is switched off and cancelled so a later boot/reschedule cannot re-arm a
  /// timestamp that is already in the past.
  ///
  /// [firedAt] is the occurrence that just rang; defaults to now.
  static Future<void> rearmAfterDismiss(int alarmId, {DateTime? firedAt}) async {
    if (_isar == null) return;
    try {
      final alarm = await _isar!.alarms.get(alarmId);
      if (alarm == null) return;

      if (alarm.repeatDays.isEmpty) {
        // The occurrence already fired; just retire it so a boot reschedule
        // cannot re-arm a timestamp in the past. Do not call cancelAlarm here:
        // that would also cancel the wake-up check just scheduled for it.
        alarm.isEnabled = false;
        await _isar!.writeTxn(() async {
          await _isar!.alarms.put(alarm);
        });
      } else {
        await scheduleAlarm(alarm, after: firedAt ?? DateTime.now());
      }
    } catch (e) {
      logError('❌ Error rearming alarm $alarmId: $e');
    }
  }

  /// Re-arm a repeating alarm after a snooze.
  ///
  /// A one-time alarm stays enabled until it is actually dismissed, so it is
  /// left alone here.
  static Future<void> rearmAfterSnooze(int alarmId, {DateTime? firedAt}) async {
    if (_isar == null) return;
    try {
      final alarm = await _isar!.alarms.get(alarmId);
      if (alarm == null || alarm.repeatDays.isEmpty) return;
      await scheduleAlarm(alarm, after: firedAt ?? DateTime.now());
    } catch (e) {
      logError('❌ Error rearming alarm $alarmId after snooze: $e');
    }
  }

  /// Reschedule all active alarms (called after boot)
  static Future<void> rescheduleAllAlarms() async {
    if (_isar == null) return;
    
    final alarms = await _isar!.alarms
        .filter()
        .isEnabledEqualTo(true)
        .findAll();
    
    logDebug('🔄 Rescheduling ${alarms.length} active alarms...');
    
    for (final alarm in alarms) {
      await scheduleAlarm(alarm);
    }
  }
  
  /// Schedule a snooze ring through AlarmManager.
  ///
  /// This is an alarm, not a notification: the Flutter process may be killed
  /// before the snooze expires. The native side uses a separate PendingIntent
  /// request code, so snoozing never overwrites the alarm's next repeat.
  static Future<void> scheduleSnooze({
    required int alarmId,
    required DateTime triggerTime,
    required String missionType,
    required int difficulty,
    bool gentleEnabled = false,
    int gentleDurationMs = 0,
  }) async {
    try {
      await _channel.invokeMethod('scheduleSnooze', {
        'alarmId': alarmId,
        'triggerTime': triggerTime.millisecondsSinceEpoch,
        'missionType': missionType,
        'difficulty': difficulty,
        'gentleEnabled': gentleEnabled,
        'gentleDurationMs': gentleDurationMs,
      });
    } catch (e) {
      logError('❌ Error scheduling snooze: $e');
    }
  }

  /// The alarm with [alarmId], or null when it no longer exists.
  static Future<Alarm?> getAlarm(int alarmId) async {
    if (_isar == null) return null;
    return _isar!.alarms.get(alarmId);
  }

  /// Ask the native side to verify the user is really awake [delay] later.
  ///
  /// At [delay] the system shows a confirmation notification and, unless the
  /// user taps "I'm awake", restarts this alarm through the normal ring path.
  /// This is scheduled with AlarmManager rather than a Flutter notification
  /// because the Flutter process may be gone by then.
  static Future<void> scheduleWakeUpCheck({
    required int alarmId,
    required String missionType,
    required int difficulty,
    Duration delay = const Duration(minutes: 5),
  }) async {
    try {
      await _channel.invokeMethod('scheduleWakeUpCheck', {
        'alarmId': alarmId,
        'missionType': missionType,
        'difficulty': difficulty,
        'delaySeconds': delay.inSeconds,
      });
    } catch (e) {
      logError('❌ Error scheduling wake-up check: $e');
    }
  }

  /// Cancel a pending wake-up check for [alarmId].
  static Future<void> cancelWakeUpCheck(int alarmId) async {
    try {
      await _channel.invokeMethod('cancelWakeUpCheck', {'alarmId': alarmId});
    } catch (e) {
      logError('❌ Error cancelling wake-up check: $e');
    }
  }

  /// The earliest moment the smart alarm may fire.
  ///
  /// Mirrors `Alarm.getEarliesWakeTime`:
  ///   min( max(alarmTime - window, sleepStart + idealSleep), alarmTime )
  ///
  /// [sleepStart] is when tracking began; [idealSleepMinutes] is the user's
  /// target sleep length. When either is unknown the window start is used.
  static DateTime earliestSmartFireTime(
    Alarm alarm, {
    DateTime? sleepStart,
    int idealSleepMinutes = 60,
  }) {
    final trigger =
        alarm.repeatDays.isEmpty ? alarm.time : calculateNextAlarmTime(alarm);

    if (!alarm.smartAlarmEnabled || alarm.smartAlarmWindowMinutes <= 0) {
      return trigger;
    }

    final windowStart =
        trigger.subtract(Duration(minutes: alarm.smartAlarmWindowMinutes));
    if (sleepStart == null) return windowStart;

    final afterIdeal = sleepStart.add(Duration(minutes: idealSleepMinutes));
    final lowerBound = afterIdeal.isAfter(windowStart) ? afterIdeal : windowStart;
    return lowerBound.isBefore(trigger) ? lowerBound : trigger;
  }

  /// Persist the barcode registered during a mission onto its alarm's
  /// missionData, so a barcode target is per-alarm rather than global (#70).
  static Future<void> setBarcodeTarget(int alarmId, String code) async {
    if (_isar == null) return;
    final alarm = await _isar!.alarms.get(alarmId);
    if (alarm == null) return;
    Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(alarm.missionData ?? '{}');
      data = decoded is Map<String, dynamic> ? decoded : {};
    } catch (_) {
      data = {};
    }
    data['registeredBarcode'] = code;
    alarm.missionData = jsonEncode(data);
    await _isar!.writeTxn(() async {
      await _isar!.alarms.put(alarm);
    });
  }

  /// Persist the snooze counter on an alarm so snooze state survives a
  /// restart (#158).
  static Future<void> setSnoozeCount(int alarmId, int count) async {
    if (_isar == null) return;
    final alarm = await _isar!.alarms.get(alarmId);
    if (alarm == null) return;
    alarm.currentSnoozeCount = count;
    await _isar!.writeTxn(() async {
      await _isar!.alarms.put(alarm);
    });
  }

  /// Record one alarm outcome.
  ///
  /// Nothing wrote `AlarmStats` before, so snooze counts, wake delay and
  /// mission times were permanently empty even though the stats screen read
  /// them. Call this on every dismiss and snooze.
  static Future<void> recordOutcome({
    required int alarmId,
    required DateTime scheduledTime,
    required int snoozeCount,
    required int missionAttempts,
    required int missionSeconds,
    required bool dismissed,
    String missionType = 'math',
    String? notes,
  }) async {
    if (_isar == null) return;
    try {
      final stats = AlarmStats.create(
        alarmId: alarmId,
        scheduledTime: scheduledTime,
      )
        ..snoozeCount = snoozeCount
        ..missionAttempts = missionAttempts
        ..missionSuccessTime = missionSeconds
        ..dismissed = dismissed
        ..missionType = missionType
        ..actualWakeTime = DateTime.now()
        ..notes = notes;
      await _isar!.writeTxn(() async {
        await _isar!.alarmStats.put(stats);
      });
    } catch (e) {
      logError('❌ Error recording alarm stats: $e');
    }
  }

  /// Stop currently ringing alarm
  static Future<void> stopAlarm() async {
    try {
      await _channel.invokeMethod('stopAlarm');
    } catch (e) {
      logError('❌ Error stopping alarm: $e');
    }
  }
  
  /// Handle method calls from native code
  static Future<dynamic> _handleMethodCall(MethodCall call) async {
    switch (call.method) {
      case 'rescheduleAlarms':
        await rescheduleAllAlarms();
        break;

      // There is deliberately no 'alarmTriggered' case: nothing in the native
      // layer ever sends it, and the handler it used to route to dereferenced
      // call.arguments unguarded (#159). Unexpected calls fall through to the
      // default branch below.

      default:
        logDebug('Unknown method call: ${call.method}');
    }
  }
  
  /// The same wall-clock time on the next calendar day.
  ///
  /// `Duration(days: 1)` is elapsed-time addition, which lands on the wrong
  /// wall-clock time across DST transitions (23:30 on a fall-back day, 01:30
  /// on a spring-forward day). Alarms are wall-clock schedules, so move the
  /// date and keep the time.
  static DateTime nextCalendarDay(DateTime time) =>
      DateTime(time.year, time.month, time.day + 1, time.hour, time.minute);

  /// The first future occurrence of a one-time alarm's wall-clock [time].
  ///
  /// A one-time alarm stored with a past time would fire the instant it is
  /// armed (#7), so roll it forward whole days - keeping the wall-clock time -
  /// until it is in the future. An already-future time is returned unchanged.
  static DateTime nextOneTimeTrigger(DateTime time, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    var candidate = time;
    while (!candidate.isAfter(reference)) {
      candidate = nextCalendarDay(candidate);
    }
    return candidate;
  }

  /// The next repeat occurrence strictly after [after].
  ///
  /// This is what re-arming needs: if a repeating alarm fires at its nominal
  /// 07:00, the next occurrence is tomorrow, not today 07:00 again.
  static DateTime nextRepeatTime(Alarm alarm, DateTime after) {
    var candidate = DateTime(
      after.year,
      after.month,
      after.day,
      alarm.time.hour,
      alarm.time.minute,
    );
    if (!candidate.isAfter(after)) {
      candidate = nextCalendarDay(candidate);
    }
    if (alarm.repeatDays.isEmpty) return candidate;

    for (int i = 0; i < 7; i++) {
      final weekday = candidate.weekday - 1; // Convert to 0-6 (Mon-Sun)
      if (alarm.repeatDays.contains(weekday)) {
        return candidate;
      }
      candidate = nextCalendarDay(candidate);
    }
    return candidate;
  }

  /// Calculate next alarm time (considering repeat days)
  static DateTime calculateNextAlarmTime(Alarm alarm) {
    final now = DateTime.now();
    var alarmTime = DateTime(
      now.year,
      now.month,
      now.day,
      alarm.time.hour,
      alarm.time.minute,
    );

    // If alarm time has passed today, move to tomorrow
    if (alarmTime.isBefore(now)) {
      alarmTime = nextCalendarDay(alarmTime);
    }
    
    // If no repeat days, return the calculated time
    if (alarm.repeatDays.isEmpty) {
      return alarmTime;
    }
    
    // Find next matching day
    for (int i = 0; i < 7; i++) {
      final weekday = alarmTime.weekday - 1; // Convert to 0-6 (Mon-Sun)
      if (alarm.repeatDays.contains(weekday)) {
        return alarmTime;
      }
      alarmTime = nextCalendarDay(alarmTime);
    }
    
    return alarmTime;
  }
}
