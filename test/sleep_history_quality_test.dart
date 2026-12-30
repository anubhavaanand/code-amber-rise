// Regression test for #191: when a day held several records (a nap plus the
// main night), the weekly chart picked `dayRecords.first` — whichever record
// Isar returned first — so it could chart the nap's quality instead of the
// night's. It now picks the longest session (the main night).

import 'package:flutter_test/flutter_test.dart';
import 'package:rise/models/sleep_record.dart';
import 'package:rise/screens/sleep_history_screen.dart';

/// A single night/nap record with a known duration and quality. `awakeMinutes`
/// is zero so `totalSleepMinutes` (a getter: wake - bed - awake) equals the
/// duration exactly.
SleepRecord _record({
  required int startHour,
  required int startMinute,
  required int durationMinutes,
  required int quality,
}) {
  final bed = DateTime(2026, 1, 1, startHour, startMinute);
  return SleepRecord()
    ..bedTime = bed
    ..wakeTime = bed.add(Duration(minutes: durationMinutes))
    ..awakeMinutes = 0
    ..sleepQuality = quality;
}

void main() {
  test('a day with a nap and the main night charts the night (#191)', () {
    final nap =
        _record(startHour: 14, startMinute: 0, durationMinutes: 30, quality: 40);
    final night = _record(
        startHour: 23, startMinute: 0, durationMinutes: 480, quality: 85);

    // The longest session wins regardless of the order Isar returned them.
    expect(dayQuality([nap, night]), 85);
    expect(dayQuality([night, nap]), 85);
  });

  test('a day with no records charts a quality of 0 (#191)', () {
    expect(dayQuality([]), 0);
  });

  test('a single record uses its own quality (#191)', () {
    final only = _record(
        startHour: 23, startMinute: 0, durationMinutes: 420, quality: 70);
    expect(dayQuality([only]), 70);
  });
}