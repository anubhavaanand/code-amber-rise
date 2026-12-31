// Unit tests for the Stats screen's pure aggregation helpers (#55, #57).

import 'package:flutter_test/flutter_test.dart';
import 'package:rise/models/alarm_stats.dart';
import 'package:rise/screens/stats_screen.dart';

AlarmStats _stat(DateTime date, {bool dismissed = true, String mission = 'math'}) {
  return AlarmStats.create(alarmId: 1, scheduledTime: date)
    ..date = date
    ..dismissed = dismissed
    ..missionType = mission;
}

void main() {
  group('missionLabel (#55)', () {
    test('maps stored enum names to display names', () {
      expect(missionLabel('math'), 'Math Problem');
      expect(missionLabel('shake'), 'Shake Phone');
      expect(missionLabel('memory'), 'Memory Game');
    });

    test('keeps unknown values and labels empty as Unknown', () {
      expect(missionLabel('custom'), 'custom');
      expect(missionLabel(''), 'Unknown');
    });
  });

  group('computeAlarmStreaks (#57)', () {
    test('counts distinct days, not alarms', () {
      final stats = [
        _stat(DateTime(2026, 3, 10, 6, 30)),
        _stat(DateTime(2026, 3, 10, 7, 0)),
        _stat(DateTime(2026, 3, 9, 7, 0)),
        _stat(DateTime(2026, 3, 8, 7, 0)),
      ];
      final result =
          computeAlarmStreaks(stats, now: DateTime(2026, 3, 10, 12));
      expect(result.current, 3);
      expect(result.best, 3);
    });

    test('finds the best run across a gap', () {
      final stats = [
        _stat(DateTime(2026, 3, 10, 7)),
        _stat(DateTime(2026, 3, 11, 7)),
        _stat(DateTime(2026, 3, 1, 7)),
        _stat(DateTime(2026, 3, 2, 7)),
        _stat(DateTime(2026, 3, 3, 7)),
      ];
      final result =
          computeAlarmStreaks(stats, now: DateTime(2026, 3, 11, 12));
      expect(result.current, 2);
      expect(result.best, 3);
    });

    test('current streak is zero when the last success is older than yesterday', () {
      final stats = [
        _stat(DateTime(2026, 3, 1, 7)),
      ];
      final result =
          computeAlarmStreaks(stats, now: DateTime(2026, 3, 10, 12));
      expect(result.current, 0);
      expect(result.best, 1);
    });

    test('ignores undismissed alarms and returns zero for no data', () {
      final stats = [
        _stat(DateTime(2026, 3, 10, 7), dismissed: false),
      ];
      final result =
          computeAlarmStreaks(stats, now: DateTime(2026, 3, 10, 12));
      expect(result.current, 0);
      expect(result.best, 0);
      expect(computeAlarmStreaks(const []).current, 0);
    });
  });
}
