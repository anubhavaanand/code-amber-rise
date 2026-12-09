// DST regression tests for AlarmService.nextCalendarDay.
//
// Duration(days: 1) is elapsed-time addition, so on DST transition days it
// lands on the wrong wall-clock time. nextCalendarDay must keep the wall
// clock and move only the date. Run with TZ=America/New_York to exercise both
// transitions (the host is UTC by default, where this is a no-op).

import 'package:flutter_test/flutter_test.dart';
import 'package:rise/services/alarm_service.dart';

void main() {
  group('nextCalendarDay', () {
    test('keeps the wall clock on an ordinary day', () {
      final d = DateTime(2026, 5, 12, 0, 30);
      expect(AlarmService.nextCalendarDay(d), DateTime(2026, 5, 13, 0, 30));
    });

    test('fall-back day: rolls to tomorrow 00:30, not today 23:30', () {
      final d = DateTime(2026, 11, 1, 0, 30); // 25-hour day in US zones
      final next = AlarmService.nextCalendarDay(d);
      expect(next.day, 2);
      expect(next.hour, 0);
      expect(next.minute, 30);
    });

    test('spring-forward day: rolls to tomorrow 00:30, not 01:30', () {
      final d = DateTime(2026, 3, 8, 0, 30); // 23-hour day in US zones
      final next = AlarmService.nextCalendarDay(d);
      expect(next.day, 9);
      expect(next.hour, 0);
      expect(next.minute, 30);
    });
  });
}
