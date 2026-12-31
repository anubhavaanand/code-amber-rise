import 'package:flutter_test/flutter_test.dart';
import 'package:rise/models/alarm.dart';
import 'package:rise/models/alarm_stats.dart';
import 'package:rise/models/sleep_record.dart';

void main() {
  group('Alarm.create factory defaults', () {
    test('sets every field to a sane default', () {
      final alarm = Alarm.create(
        time: DateTime(2026, 3, 10, 7, 30),
        label: 'Work',
        missionType: MissionType.shake,
        missionDifficulty: 4,
      );

      expect(alarm.time, DateTime(2026, 3, 10, 7, 30));
      expect(alarm.label, 'Work');
      expect(alarm.missionType, MissionType.shake);
      expect(alarm.missionDifficulty, 4);
      expect(alarm.isEnabled, true);
      expect(alarm.repeatDays, isEmpty);
      expect(alarm.wakeUpCheckEnabled, true);
      expect(alarm.soundPath, 'default');
      expect(alarm.volume, 1.0);
      expect(alarm.vibrate, true);
      expect(alarm.missionData, isNull);
      expect(alarm.lastTriggered, isNull);
      expect(alarm.skipCount, 0);
      expect(alarm.smartAlarmEnabled, false);
      expect(alarm.smartAlarmWindowMinutes, 30);
      expect(alarm.gentleWakeEnabled, true);
      expect(alarm.gentleWakeDurationSeconds, 60);
      expect(alarm.challengeModeEnabled, false);
      expect(alarm.challengeMissions, isEmpty);
      expect(alarm.isNapAlarm, false);
      expect(alarm.napDurationMinutes, 0);
      expect(alarm.snoozeDurationMinutes, 5);
      expect(alarm.maxSnoozeCount, 3);
      expect(alarm.currentSnoozeCount, 0);
      expect(alarm.mathBeforeSnooze, false);
      expect(alarm.noPhoneFlip, false);
      expect(alarm.captchaRequired, false);
      expect(alarm.preAlarmEnabled, false);
      expect(alarm.preAlarmMinutes, 5);
      expect(alarm.weatherAnnouncementEnabled, false);
      expect(alarm.showMotivationalQuote, true);
      expect(alarm.spotifyPlaylistUri, isNull);
      expect(alarm.fadeInMusic, true);
    });

    test('uses default label and difficulty when omitted', () {
      final alarm = Alarm.create(time: DateTime(2026, 3, 10, 7));
      expect(alarm.label, 'Alarm');
      expect(alarm.missionType, MissionType.math);
      expect(alarm.missionDifficulty, 3);
    });
  });

  group('Alarm.createNap factory defaults', () {
    test('sets nap-specific defaults', () {
      final alarm = Alarm.createNap(
        durationMinutes: 30,
        missionType: MissionType.typing,
      );

      expect(alarm.isNapAlarm, true);
      expect(alarm.napDurationMinutes, 30);
      expect(alarm.missionType, MissionType.typing);
      expect(alarm.missionDifficulty, 1);
      expect(alarm.wakeUpCheckEnabled, false);
      expect(alarm.soundPath, 'gentle');
      expect(alarm.volume, 0.7);
      expect(alarm.label, 'Nap Alarm');
      expect(alarm.snoozeDurationMinutes, 2);
      expect(alarm.maxSnoozeCount, 1);
      expect(alarm.currentSnoozeCount, 0);
      expect(alarm.smartAlarmWindowMinutes, 5);
      expect(alarm.showMotivationalQuote, false);
      expect(alarm.preAlarmMinutes, 0);
    });

    test('time is now plus duration', () {
      final before = DateTime.now();
      final alarm = Alarm.createNap(durationMinutes: 45);
      final after = DateTime.now();
      expect(alarm.time.isAfter(before), isTrue);
      expect(alarm.time.isBefore(after.add(const Duration(minutes: 46))), isTrue);
    });
  });

  group('Alarm.timeString', () {
    test('formats HH:mm with leading zeros', () {
      final alarm = Alarm.create(time: DateTime(2026, 3, 10, 7, 5));
      expect(alarm.timeString, '07:05');
    });

    test('handles noon and midnight', () {
      expect(Alarm.create(time: DateTime(2026, 3, 10, 0, 0)).timeString, '00:00');
      expect(Alarm.create(time: DateTime(2026, 3, 10, 12, 0)).timeString, '12:00');
      expect(Alarm.create(time: DateTime(2026, 3, 10, 13, 9)).timeString, '13:09');
    });
  });

  group('Alarm.repeatDaysString', () {
    test('empty repeats are one-time', () {
      expect(Alarm.create(time: DateTime(2026, 3, 10, 7)).repeatDaysString, 'One-time');
    });

    test('all seven days are every day', () {
      final alarm = Alarm.create(time: DateTime(2026, 3, 10, 7))
        ..repeatDays = [0, 1, 2, 3, 4, 5, 6];
      expect(alarm.repeatDaysString, 'Every day');
    });

    test('weekdays only (Mon-Fri) are weekdays', () {
      final alarm = Alarm.create(time: DateTime(2026, 3, 10, 7))
        ..repeatDays = [0, 1, 2, 3, 4];
      expect(alarm.repeatDaysString, 'Weekdays');
    });

    test('custom selection lists day names', () {
      final alarm = Alarm.create(time: DateTime(2026, 3, 10, 7))
        ..repeatDays = [0, 2, 4];
      expect(alarm.repeatDaysString, 'Mon, Wed, Fri');
    });

    test('custom selection lists days in stored order', () {
      final alarm = Alarm.create(time: DateTime(2026, 3, 10, 7))
        ..repeatDays = [5, 2];
      expect(alarm.repeatDaysString, 'Sat, Wed');
    });
  });

  group('MissionType extension', () {
    test('displayName for all eight values', () {
      expect(MissionType.math.displayName, 'Math Problem');
      expect(MissionType.shake.displayName, 'Shake Phone');
      expect(MissionType.squat.displayName, 'Do Squats');
      expect(MissionType.barcode.displayName, 'Scan Barcode');
      expect(MissionType.photo.displayName, 'Take Photo');
      expect(MissionType.typing.displayName, 'Type Text');
      expect(MissionType.walking.displayName, 'Walk Steps');
      expect(MissionType.memory.displayName, 'Memory Game');
    });

    test('icon for all eight values', () {
      expect(MissionType.math.icon, '🔢');
      expect(MissionType.shake.icon, '📳');
      expect(MissionType.squat.icon, '🏋️');
      expect(MissionType.barcode.icon, '📷');
      expect(MissionType.photo.icon, '📸');
      expect(MissionType.typing.icon, '⌨️');
      expect(MissionType.walking.icon, '🚶');
      expect(MissionType.memory.icon, '🧠');
    });

    test('description for all eight values', () {
      expect(MissionType.math.description, 'Solve math problems to dismiss alarm');
      expect(MissionType.shake.description, 'Shake your phone vigorously');
      expect(MissionType.squat.description, 'Do squats with camera detection');
      expect(MissionType.barcode.description, 'Scan a preset barcode');
      expect(MissionType.photo.description, 'Take a photo at a specific location');
      expect(MissionType.typing.description, 'Type a random sentence correctly');
      expect(MissionType.walking.description, 'Walk a certain number of steps');
      expect(MissionType.memory.description, 'Complete a memory matching game');
    });
  });

  group('SleepRecord.create factory', () {
    test('sets every field to its provided/default value', () {
      final bed = DateTime(2026, 3, 10, 23, 0);
      final wake = DateTime(2026, 3, 11, 7, 0);
      final record = SleepRecord.create(
        bedTime: bed,
        wakeTime: wake,
        sleepQuality: 85,
        deepSleepMinutes: 90,
        lightSleepMinutes: 180,
        remSleepMinutes: 90,
        awakeMinutes: 30,
        movementData: [0.1, 0.2],
        notes: 'test',
        smartAlarmUsed: true,
      );

      expect(record.bedTime, bed);
      expect(record.wakeTime, wake);
      expect(record.sleepQuality, 85);
      expect(record.deepSleepMinutes, 90);
      expect(record.lightSleepMinutes, 180);
      expect(record.remSleepMinutes, 90);
      expect(record.awakeMinutes, 30);
      expect(record.movementData, [0.1, 0.2]);
      expect(record.notes, 'test');
      expect(record.smartAlarmUsed, true);
    });

    test('defaults movementData to empty list', () {
      final record = SleepRecord.create(
        bedTime: DateTime(2026, 3, 10, 23),
        wakeTime: DateTime(2026, 3, 11, 7),
      );
      expect(record.movementData, isEmpty);
    });

    test('defaults sleepQuality to 0', () {
      final record = SleepRecord.create(
        bedTime: DateTime(2026, 3, 10, 23),
        wakeTime: DateTime(2026, 3, 11, 7),
      );
      expect(record.sleepQuality, 0);
    });
  });

  group('SleepRecord.getters', () {
    test('totalSleepMinutes excludes awake time', () {
      final record = SleepRecord.create(
        bedTime: DateTime(2026, 3, 10, 23, 0),
        wakeTime: DateTime(2026, 3, 11, 7, 0), // 8h = 480m
        awakeMinutes: 30,
      );
      expect(record.totalSleepMinutes, 450);
    });

    test('timeInBed includes all time in bed', () {
      final record = SleepRecord.create(
        bedTime: DateTime(2026, 3, 10, 23, 0),
        wakeTime: DateTime(2026, 3, 11, 7, 0),
      );
      expect(record.timeInBed, const Duration(hours: 8));
    });

    test('sleepDurationString formats Hh Mm', () {
      final record = SleepRecord.create(
        bedTime: DateTime(2026, 3, 10, 23, 0),
        wakeTime: DateTime(2026, 3, 11, 7, 30), // 8.5h
        awakeMinutes: 0,
      );
      expect(record.sleepDurationString, '8h 30m');
    });

    test('sleepEfficiency is total over time in bed', () {
      final record = SleepRecord.create(
        bedTime: DateTime(2026, 3, 10, 23, 0),
        wakeTime: DateTime(2026, 3, 11, 7, 0), // 480m in bed
        awakeMinutes: 120, // 360m sleep
      );
      expect(record.sleepEfficiency, 75.0);
    });

    test('sleepEfficiency is zero with no time in bed', () {
      final record = SleepRecord.create(
        bedTime: DateTime(2026, 3, 10, 23, 0),
        wakeTime: DateTime(2026, 3, 10, 23, 0),
      );
      expect(record.sleepEfficiency, 0);
    });
  });

  group('SleepRecord.qualityRating', () {
    test('thresholds', () {
      final r = SleepRecord.create(
        bedTime: DateTime(2026, 3, 10, 23),
        wakeTime: DateTime(2026, 3, 11, 7),
      );
      r.sleepQuality = 95; expect(r.qualityRating, 'Excellent');
      r.sleepQuality = 80; expect(r.qualityRating, 'Excellent');
      r.sleepQuality = 79; expect(r.qualityRating, 'Good');
      r.sleepQuality = 60; expect(r.qualityRating, 'Good');
      r.sleepQuality = 59; expect(r.qualityRating, 'Fair');
      r.sleepQuality = 40; expect(r.qualityRating, 'Fair');
      r.sleepQuality = 39; expect(r.qualityRating, 'Poor');
      r.sleepQuality = 20; expect(r.qualityRating, 'Poor');
      r.sleepQuality = 19; expect(r.qualityRating, 'Very Poor');
      r.sleepQuality = 0; expect(r.qualityRating, 'Very Poor');
    });
  });

  group('SleepRecord.qualityColor', () {
    test('thresholds', () {
      final r = SleepRecord.create(
        bedTime: DateTime(2026, 3, 10, 23),
        wakeTime: DateTime(2026, 3, 11, 7),
      );
      r.sleepQuality = 80; expect(r.qualityColor, 0xFF00FF88);
      r.sleepQuality = 60; expect(r.qualityColor, 0xFF00F5FF);
      r.sleepQuality = 40; expect(r.qualityColor, 0xFFFFD700);
      r.sleepQuality = 20; expect(r.qualityColor, 0xFFFF9500);
      r.sleepQuality = 0; expect(r.qualityColor, 0xFFFF3366);
    });
  });

  group('SleepPhase extension', () {
    test('displayName for all four phases', () {
      expect(SleepPhase.awake.displayName, 'Awake');
      expect(SleepPhase.light.displayName, 'Light Sleep');
      expect(SleepPhase.deep.displayName, 'Deep Sleep');
      expect(SleepPhase.unknown.displayName, 'Unknown');
    });

    test('color for all four phases', () {
      expect(SleepPhase.awake.color, 0xFFFF3366);
      expect(SleepPhase.light.color, 0xFF00F5FF);
      expect(SleepPhase.deep.color, 0xFF6366F1);
      expect(SleepPhase.unknown.color, 0xFF8E8E93);
    });
  });

  group('AlarmStats.create factory', () {
    test('sets defaults', () {
      final stats = AlarmStats.create(
        alarmId: 42,
        scheduledTime: DateTime(2026, 3, 10, 7, 0),
      );

      expect(stats.alarmId, 42);
      expect(stats.scheduledTime, DateTime(2026, 3, 10, 7, 0));
      expect(stats.actualWakeTime, isNull);
      expect(stats.snoozeCount, 0);
      expect(stats.missionAttempts, 0);
      expect(stats.missionSuccessTime, 0);
      expect(stats.dismissed, false);
      expect(stats.missionType, '');
      expect(stats.notes, isNull);
    });
  });

  group('AlarmStats.wakeDelay', () {
    test('is zero when not yet woken', () {
      final stats = AlarmStats.create(
        alarmId: 1,
        scheduledTime: DateTime(2026, 3, 10, 7, 0),
      );
      expect(stats.wakeDelay, 0);
    });

    test('returns minutes between scheduled and actual wake', () {
      final stats = AlarmStats.create(
        alarmId: 1,
        scheduledTime: DateTime(2026, 3, 10, 7, 0),
      )..actualWakeTime = DateTime(2026, 3, 10, 7, 12);
      expect(stats.wakeDelay, 12);
    });

    test('clamps an early smart-alarm wake-up to zero (#47, #58)', () {
      final stats = AlarmStats.create(
        alarmId: 1,
        scheduledTime: DateTime(2026, 3, 10, 7, 0),
      )..actualWakeTime = DateTime(2026, 3, 10, 6, 45);
      expect(stats.wakeDelay, 0);
    });
  });

  group('AggregatedStats.forWeek factory', () {
    test('sets defaults', () {
      final stats = AggregatedStats.forWeek(DateTime(2026, 3, 9));
      expect(stats.weekStartDate, DateTime(2026, 3, 9));
      expect(stats.totalAlarms, 0);
      expect(stats.missedAlarms, 0);
      expect(stats.snoozedAlarms, 0);
      expect(stats.avgWakeDelay, 0);
      expect(stats.avgMissionTime, 0);
      expect(stats.bestStreak, 0);
      expect(stats.currentStreak, 0);
      expect(stats.missionTypeUsageJson, '{}');
    });
  });

  group('AggregatedStats.successRate', () {
    test('is zero with no alarms', () {
      final stats = AggregatedStats.forWeek(DateTime(2026, 3, 9));
      expect(stats.successRate, 0);
    });

    test('is 100 with no misses', () {
      final stats = AggregatedStats.forWeek(DateTime(2026, 3, 9))
        ..totalAlarms = 10
        ..missedAlarms = 0;
      expect(stats.successRate, 100);
    });

    test('is proportional with misses', () {
      final stats = AggregatedStats.forWeek(DateTime(2026, 3, 9))
        ..totalAlarms = 10
        ..missedAlarms = 3;
      expect(stats.successRate, 70);
    });
  });

  group('AggregatedStats.successRateString', () {
    test('formats to one decimal with percent sign', () {
      final stats = AggregatedStats.forWeek(DateTime(2026, 3, 9))
        ..totalAlarms = 3
        ..missedAlarms = 1;
      expect(stats.successRateString, '66.7%');
    });
  });

  group('MotivationalQuotes', () {
    test('getRandomQuote returns a known quote', () {
      for (var i = 0; i < 100; i++) {
        final q = MotivationalQuotes.getRandomQuote();
        expect(MotivationalQuotes.quotes, contains(q));
      }
    });

    test('getQuoteOfTheDay returns a known quote', () {
      final q = MotivationalQuotes.getQuoteOfTheDay();
      expect(MotivationalQuotes.quotes, contains(q));
    });

    test('quotes list is non-empty', () {
      expect(MotivationalQuotes.quotes, isNotEmpty);
    });
  });

  group('NapPresets', () {
    test('presets map has all five entries', () {
      expect(NapPresets.presets['Power Nap'], 20);
      expect(NapPresets.presets['Short Rest'], 30);
      expect(NapPresets.presets['Deep Rest'], 45);
      expect(NapPresets.presets['Full Cycle'], 90);
      expect(NapPresets.presets['Extended Rest'], 120);
      expect(NapPresets.presets.length, 5);
    });

    test('getDescription returns text for known presets', () {
      expect(NapPresets.getDescription('Power Nap'), 'Quick energy boost without deep sleep');
      expect(NapPresets.getDescription('Short Rest'), 'Light sleep for refreshment');
      expect(NapPresets.getDescription('Deep Rest'), 'Includes some deep sleep phases');
      expect(NapPresets.getDescription('Full Cycle'), 'Complete sleep cycle with REM');
      expect(NapPresets.getDescription('Extended Rest'), 'Two full sleep cycles');
    });

    test('Custom has a description (#218)', () {
      expect(NapPresets.getDescription('Custom'), 'Custom nap length you choose');
    });

    test('getDescription returns empty string for unknown names', () {
      expect(NapPresets.getDescription(''), '');
      expect(NapPresets.getDescription('Unknown'), '');
    });
  });

  group('SleepRecord maths (#37, #41)', () {
    test('totalSleepMinutes never goes negative', () {
      final record = SleepRecord.create(
        bedTime: DateTime(2026, 3, 10, 22),
        wakeTime: DateTime(2026, 3, 11, 6),
        awakeMinutes: 900,
      );
      expect(record.totalSleepMinutes, 0);
      expect(record.sleepEfficiency, 0);
    });

    test('efficiency is clamped to 0..100', () {
      final record = SleepRecord.create(
        bedTime: DateTime(2026, 3, 10, 22),
        wakeTime: DateTime(2026, 3, 11, 6),
        awakeMinutes: 30,
      );
      expect(record.sleepEfficiency, closeTo(93.75, 0.01));
      expect(record.sleepEfficiency, inInclusiveRange(0, 100));

      final inverted = SleepRecord.create(
        bedTime: DateTime(2026, 3, 11, 6),
        wakeTime: DateTime(2026, 3, 10, 22),
      );
      expect(inverted.sleepEfficiency, 0);
    });

    test('create clamps quality and negative phase minutes before persistence', () {
      final record = SleepRecord.create(
        bedTime: DateTime(2026, 3, 10, 22),
        wakeTime: DateTime(2026, 3, 11, 6),
        sleepQuality: 140,
        deepSleepMinutes: -30,
        lightSleepMinutes: -5,
        remSleepMinutes: -1,
        awakeMinutes: -10,
      );
      expect(record.sleepQuality, 100);
      expect(record.deepSleepMinutes, 0);
      expect(record.lightSleepMinutes, 0);
      expect(record.remSleepMinutes, 0);
      expect(record.awakeMinutes, 0);
    });
  });


  group('Alarm.repeatDaysString out-of-range guards (#44)', () {
    test('ignores invalid weekdays instead of throwing RangeError', () {
      final alarm = Alarm.create(time: DateTime(2026, 3, 10, 7))
        ..repeatDays = [0, 1, 99, -1];
      expect(alarm.repeatDaysString, 'Mon, Tue');
    });

    test('all-invalid weekdays fall back to one-time', () {
      final alarm = Alarm.create(time: DateTime(2026, 3, 10, 7))
        ..repeatDays = [7, 42];
      expect(alarm.repeatDaysString, 'One-time');
    });

    test('duplicate weekdays are de-duplicated', () {
      final alarm = Alarm.create(time: DateTime(2026, 3, 10, 7))
        ..repeatDays = [4, 0, 0, 2];
      expect(alarm.repeatDaysString, 'Fri, Mon, Wed');
    });
  });
}
