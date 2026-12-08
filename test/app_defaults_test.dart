// Tests for the default new-alarm time used by the '/alarm-new' route.

import 'package:flutter_test/flutter_test.dart';
import 'package:rise/app.dart';

void main() {
  group('defaultNewAlarmTime', () {
    test('picks 07:00 today when it is still ahead', () {
      final now = DateTime(2026, 12, 9, 5, 0);
      expect(defaultNewAlarmTime(now), DateTime(2026, 12, 9, 7));
    });

    test('rolls to 07:00 tomorrow when 07:00 has passed', () {
      final now = DateTime(2026, 12, 9, 8, 30);
      expect(defaultNewAlarmTime(now), DateTime(2026, 12, 10, 7));
    });

    test('rolls to tomorrow when it is exactly 07:00', () {
      final now = DateTime(2026, 12, 9, 7, 0);
      expect(defaultNewAlarmTime(now), DateTime(2026, 12, 10, 7));
    });
  });
}