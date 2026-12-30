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
    test('one-time alarm fires on its next future occurrence', () {
      final now = DateTime.now();
      final later = now.add(const Duration(hours: 2));
      final todayAt =
          DateTime(now.year, now.month, now.day, later.hour, later.minute);
      final alarm = _alarmAt(todayAt);

      final next = AlarmService.calculateNextAlarmTime(alarm);

      // Derive the expected day instead of hard-coding today: within the last
      // two hours of the day, now + 2h wraps to tomorrow's wall-clock time,
      // so an alarm built on today's date is already in the past and must
      // correctly roll forward one day.
      // Derive the expectation with calendar-day arithmetic, not elapsed-time
      // addition: on DST transition days now + 2h and a rolled-over alarm do
      // not share a wall-clock hour, so asserting later.hour directly fails.
      final expected = todayAt.isAfter(now)
          ? todayAt
          : AlarmService.nextCalendarDay(todayAt);
      expect(next.year, expected.year);
      expect(next.month, expected.month);
      expect(next.day, expected.day);
      expect(next.hour, expected.hour);
      expect(next.minute, expected.minute);
    });

    test('one-time alarm earlier today rolls to the next occurrence', () {
      final now = DateTime.now();
      // Two hours ago, expressed as a wall-clock time on today's date.
      final earlier = now.subtract(const Duration(hours: 2));
      final alarm = _alarmAt(
        DateTime(now.year, now.month, now.day, earlier.hour, earlier.minute),
      );

      final next = AlarmService.calculateNextAlarmTime(alarm);

      // The contract that matters: a one-time alarm never fires in the past,
      // and it preserves its wall-clock hour and minute.
      expect(next.isAfter(now), isTrue,
          reason: 'a one-time alarm must never fire immediately');
      expect(next.hour, earlier.hour);
      expect(next.minute, earlier.minute);

      // Derive the expected day instead of hard-coding "tomorrow": before 02:00
      // the two-hours-ago instant lands on yesterday, so the alarm built on
      // today's date is still in the future and must stay on today. The old
      // version asserted tomorrow unconditionally and failed in that window.
      final todayAt =
          DateTime(now.year, now.month, now.day, earlier.hour, earlier.minute);
      final expected =
          todayAt.isAfter(now) ? todayAt : todayAt.add(const Duration(days: 1));
      expect(next.year, expected.year);
      expect(next.month, expected.month);
      expect(next.day, expected.day);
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
      // next fire must be tomorrow. Derive the expected day rather than
      // hard-coding it: during the first minute of the day 00:01 is still in
      // the future, so the next fire is today.
      final alarm = _alarmAt(
        DateTime(now.year, now.month, now.day, 0, 1),
        repeatDays: const [0, 1, 2, 3, 4, 5, 6],
      );
      final next = AlarmService.calculateNextAlarmTime(alarm);
      final todayAt = DateTime(now.year, now.month, now.day, 0, 1);
      final expected =
          todayAt.isAfter(now) ? todayAt : todayAt.add(const Duration(days: 1));
      expect(next.year, expected.year);
      expect(next.month, expected.month);
      expect(next.day, expected.day);
      expect(next.hour, 0);
      expect(next.minute, 1);
    });
  });

  group('nextOneTimeTrigger', () {
    test('keeps a one-time alarm time that is still in the future', () {
      final now = DateTime(2026, 1, 1, 8, 0);
      final future = DateTime(2026, 1, 1, 9, 30);
      expect(AlarmService.nextOneTimeTrigger(future, now: now), future);
    });

    test('rolls a past one-time alarm forward to the next day (#7)', () {
      final now = DateTime(2026, 1, 1, 9, 0);
      final past = DateTime(2026, 1, 1, 7, 0);
      final next = AlarmService.nextOneTimeTrigger(past, now: now);
      expect(next.year, 2026);
      expect(next.month, 1);
      expect(next.day, 2);
      expect(next.hour, 7);
      expect(next.minute, 0);
    });

    test('rolls a time far in the past forward until it is future', () {
      final now = DateTime(2026, 3, 10, 12, 0);
      final past = DateTime(2026, 1, 1, 6, 45);
      final next = AlarmService.nextOneTimeTrigger(past, now: now);
      expect(next.isAfter(now), isTrue);
      expect(next.hour, 6);
      expect(next.minute, 45);
    });
  });
}
