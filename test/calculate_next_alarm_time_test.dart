// Tests for AlarmService.calculateNextAlarmTime.
//
// The function reads DateTime.now() internally, so tests use relative times
// (today/tomorrow, alarm times derived from now) rather than fixed dates.

import 'package:flutter_test/flutter_test.dart';
import 'package:rise/models/alarm.dart';
import 'package:rise/services/alarm_service.dart';

Alarm _alarmAt(DateTime time, {List<int> repeatDays = const []}) {
  return Alarm.create(time: time)..repeatDays = repeatDays;
}

void main() {
  group('calculateNextAlarmTime', () {
    test('one-time alarm later today fires today', () {
      final now = DateTime.now();
      final later = now.add(const Duration(hours: 2));
      final alarm = _alarmAt(DateTime(now.year, now.month, now.day, later.hour, later.minute));

      final next = AlarmService.calculateNextAlarmTime(alarm);
      expect(next.year, now.year);
      expect(next.month, now.month);
      expect(next.day, now.day);
    });

    test('one-time alarm earlier today rolls to tomorrow', () {
      final now = DateTime.now();
      final earlier = now.subtract(const Duration(hours: 2));
      final alarm = _alarmAt(
        DateTime(now.year, now.month, now.day, earlier.hour, earlier.minute),
      );

      final next = AlarmService.calculateNextAlarmTime(alarm);
      final expected = DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
      expect(next.year, expected.year);
      expect(next.month, expected.month);
      expect(next.day, expected.day);
      expect(next.hour, earlier.hour);
      expect(next.minute, earlier.minute);
    });

    test('repeating alarm returns the next matching weekday', () {
      final now = DateTime.now();
      final alarm = _alarmAt(
        DateTime(now.year, now.month, now.day, 23, 59),
        repeatDays: const [0, 1, 2, 3, 4, 5, 6], // every day
      );
      final next = AlarmService.calculateNextAlarmTime(alarm);
      expect(next.isAfter(now), isTrue);
      // 23:59 today may already be in the past this minute; allow tomorrow too.
      expect(next.isBefore(now.add(const Duration(days: 2))), isTrue);
    });

    test('repeating alarm skips days not in repeatDays', () {
      final now = DateTime.now();
      // Repeat only on the weekday opposite today; result must land on that day.
      final targetWeekday = (now.weekday % 7) + 1; // 1..7 next weekday
      final repeatIndex = (targetWeekday + 6) % 7; // convert to 0 = Monday
      final alarm = _alarmAt(
        DateTime(now.year, now.month, now.day, 12, 0),
        repeatDays: [repeatIndex],
      );
      final next = AlarmService.calculateNextAlarmTime(alarm);
      expect((next.weekday + 6) % 7, repeatIndex);
      expect(next.isAfter(now), isTrue);
      expect(
        next.difference(now).inDays,
        lessThanOrEqualTo(7),
      );
    });

    test('repeating alarm scheduled earlier today still fires this week', () {
      final now = DateTime.now();
      // Pick a time that has already passed today; with all days enabled the
      // next fire must be tomorrow.
      final alarm = _alarmAt(
        DateTime(now.year, now.month, now.day, 0, 1),
        repeatDays: const [0, 1, 2, 3, 4, 5, 6],
      );
      final next = AlarmService.calculateNextAlarmTime(alarm);
      final expected = DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
      expect(next.year, expected.year);
      expect(next.month, expected.month);
      expect(next.day, expected.day);
      expect(next.hour, 0);
      expect(next.minute, 1);
    });
  });
}
