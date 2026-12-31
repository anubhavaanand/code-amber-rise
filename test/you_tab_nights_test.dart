// Unit tests for You tab night/nap classification and streak grouping
// (#60, #61).

import 'package:flutter_test/flutter_test.dart';
import 'package:rise/models/sleep_record.dart';
import 'package:rise/screens/you_tab.dart';

SleepRecord _sleep(DateTime bed, int hours) => SleepRecord.create(
      bedTime: bed,
      wakeTime: bed.add(Duration(hours: hours)),
    );

void main() {
  group('night vs nap (#60)', () {
    test('a two-hour sleep is a nap, a six-hour sleep is a night', () {
      expect(isNightSleep(_sleep(DateTime(2026, 3, 10, 14), 2)), isFalse);
      expect(isNightSleep(_sleep(DateTime(2026, 3, 10, 22), 6)), isTrue);
    });

    test('nightOf puts after-midnight bedtimes on the previous night', () {
      final late = _sleep(DateTime(2026, 3, 11, 1), 6);
      expect(nightOf(late), DateTime.utc(2026, 3, 10));
      final evening = _sleep(DateTime(2026, 3, 10, 22), 6);
      expect(nightOf(evening), DateTime.utc(2026, 3, 10));
    });
  });

  group('nightStreaks (#61)', () {
    final now = DateTime(2026, 3, 11, 12);

    test('naps do not extend a streak', () {
      final records = [
        _sleep(DateTime(2026, 3, 10, 22), 7),
        _sleep(DateTime(2026, 3, 11, 13), 2), // today's nap
        _sleep(DateTime(2026, 3, 9, 22), 7),
      ];
      final result = nightStreaks(records, 7 * 60, now: now);
      expect(result.current, 2);
      expect(result.best, 2);
    });

    test('two records on one night count as one streak night', () {
      final records = [
        _sleep(DateTime(2026, 3, 10, 22), 4),
        _sleep(DateTime(2026, 3, 11, 2), 4),
      ];
      final result = nightStreaks(records, 7 * 60, now: now);
      // Both belong to the night of Mar 10 and total 8h >= 7h.
      expect(result.current, 1);
      expect(result.best, 1);
    });

    test('a missed night breaks the current streak', () {
      final records = [
        _sleep(DateTime(2026, 3, 10, 22), 7),
        _sleep(DateTime(2026, 3, 8, 22), 7),
      ];
      final result = nightStreaks(records, 7 * 60, now: now);
      expect(result.current, 1);
      expect(result.best, 1);
    });

    test('best streak finds the longest run across history', () {
      final records = [
        _sleep(DateTime(2026, 3, 10, 22), 7),
        _sleep(DateTime(2026, 3, 5, 22), 7),
        _sleep(DateTime(2026, 3, 6, 22), 7),
        _sleep(DateTime(2026, 3, 7, 22), 7),
      ];
      final result = nightStreaks(records, 7 * 60, now: now);
      expect(result.current, 1);
      expect(result.best, 3);
    });
  });
}
