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
  static Future<void> scheduleAlarm(Alarm alarm, {DateTime? after}) async {
    if (_isar == null) throw Exception('AlarmService not initialized');
    
    try {
      // Save to database first
      await _isar!.writeTxn(() async {
        await _isar!.alarms.put(alarm);
      });
      
      // Schedule via native code.
      // Repeat alarms store a fixed DateTime, so the actual trigger must be
      // recomputed from the repeat days - otherwise a repeat alarm reschedules
      // itself in the past and fires immediately (e.g. after a reboot).
      final triggerTime = alarm.repeatDays.isEmpty
          ? alarm.time
          : after == null
              ? calculateNextAlarmTime(alarm)
              : nextRepeatTime(alarm, after);

      await _channel.invokeMethod('scheduleAlarm', {
        'alarmId': alarm.id,
        'triggerTime': triggerTime.millisecondsSinceEpoch,
        'missionType': alarm.missionType.name,
        'difficulty': alarm.missionDifficulty,
        'gentleEnabled': alarm.gentleWakeEnabled,
        'gentleDurationMs': alarm.gentleWakeDurationSeconds * 1000,
        'smartAlarmEnabled': alarm.smartAlarmEnabled,
        'smartAlarmWindowMinutes': alarm.smartAlarmWindowMinutes,
      });
      
      logDebug('✅ Alarm ${alarm.id} scheduled for ${alarm.timeString}');
    } catch (e) {
      logError('❌ Error scheduling alarm: $e');
      rethrow;
    }
  }
  
  /// Cancel an alarm
  static Future<void> cancelAlarm(int alarmId) async {
    try {
      await _channel.invokeMethod('cancelAlarm', {'alarmId': alarmId});
      logDebug('🔕 Alarm $alarmId cancelled');
    } catch (e) {
      logError('❌ Error cancelling alarm: $e');
    }
  }
  
  /// Update alarm enabled state
  static Future<void> toggleAlarm(Alarm alarm) async {
    alarm.isEnabled = !alarm.isEnabled;
    
    if (alarm.isEnabled) {
      await scheduleAlarm(alarm);
    } else {
      await cancelAlarm(alarm.id);
      
      // Update in database
      await _isar!.writeTxn(() async {
        await _isar!.alarms.put(alarm);
      });
    }
  }
  
  /// Delete an alarm completely
  static Future<void> deleteAlarm(Alarm alarm) async {
    await cancelAlarm(alarm.id);
    
    await _isar!.writeTxn(() async {
      await _isar!.alarms.delete(alarm.id);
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
  
  /// Start the native sleep-tracking service for [alarm].
  ///
  /// The service samples the accelerometer all night and fires the alarm early
  /// once it sees light sleep inside [earliestFireTime].
  static Future<void> startSleepTracking(
    Alarm alarm, {
    required DateTime earliestFireTime,
  }) async {
    final triggerTime = alarm.repeatDays.isEmpty
        ? alarm.time
        : calculateNextAlarmTime(alarm);

    await _channel.invokeMethod('startSleepTracking', {
      'alarmId': alarm.id,
      'triggerTime': triggerTime.millisecondsSinceEpoch,
      'earliestFireTime': earliestFireTime.millisecondsSinceEpoch,
      'missionType': alarm.missionType.name,
      'difficulty': alarm.missionDifficulty,
    });
  }

  /// Stop the native sleep-tracking service.
  static Future<void> stopSleepTracking() async {
    try {
      await _channel.invokeMethod('stopSleepTracking');
    } catch (e) {
      logError('❌ Error stopping sleep tracking: $e');
    }
  }

  /// Whether the native tracking service is currently running.
  static Future<bool> isSleepTracking() async {
    try {
      return await _channel.invokeMethod<bool>('isSleepTracking') ?? false;
    } catch (_) {
      return false;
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
        
      case 'alarmTriggered':
        final alarmId = call.arguments['alarmId'] as int;
        logDebug('🔔 Alarm $alarmId triggered from native');
        // Update last triggered time
        final alarm = await _isar!.alarms.get(alarmId);
        if (alarm != null) {
          alarm.lastTriggered = DateTime.now();
          await _isar!.writeTxn(() async {
            await _isar!.alarms.put(alarm);
          });
        }
        break;
        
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
