import 'dart:math' as math;

import 'package:isar/isar.dart';

part 'sleep_record.g.dart';

@Collection()
class SleepRecord {
  Id id = Isar.autoIncrement;
  
  @Index()
  late DateTime bedTime;
  late DateTime wakeTime;
  late int sleepQuality; // 0-100 score
  late int deepSleepMinutes;
  late int lightSleepMinutes;
  late int remSleepMinutes;
  late int awakeMinutes;
  late List<double> movementData; // Movement intensity per 10-min bucket
  // Epoch milliseconds of each bucket's start, parallel to [movementData]
  // (#154). Empty for records written before timestamps were recorded.
  late List<int> movementTimestamps;
  late String? notes;
  late bool smartAlarmUsed;
  
  SleepRecord();
  
  factory SleepRecord.create({
    required DateTime bedTime,
    required DateTime wakeTime,
    int sleepQuality = 0,
    int deepSleepMinutes = 0,
    int lightSleepMinutes = 0,
    int remSleepMinutes = 0,
    int awakeMinutes = 0,
    List<double>? movementData,
    List<int>? movementTimestamps,
    String? notes,
    bool smartAlarmUsed = false,
  }) {
    return SleepRecord()
      ..bedTime = bedTime
      ..wakeTime = wakeTime
      ..sleepQuality = sleepQuality.clamp(0, 100)
      ..deepSleepMinutes = math.max(0, deepSleepMinutes)
      ..lightSleepMinutes = math.max(0, lightSleepMinutes)
      ..remSleepMinutes = math.max(0, remSleepMinutes)
      ..awakeMinutes = math.max(0, awakeMinutes)
      ..movementData = movementData ?? []
      ..movementTimestamps = movementTimestamps ?? []
      ..notes = notes
      ..smartAlarmUsed = smartAlarmUsed;
  }
  
  /// Total sleep duration in minutes
  @ignore
  int get totalSleepMinutes {
    final asleep = wakeTime.difference(bedTime).inMinutes - awakeMinutes;
    return asleep < 0 ? 0 : asleep;
  }
  
  /// Total time in bed
  @ignore
  Duration get timeInBed => wakeTime.difference(bedTime);
  
  /// Formatted sleep duration
  @ignore
  String get sleepDurationString {
    final hours = totalSleepMinutes ~/ 60;
    final minutes = totalSleepMinutes % 60;
    return '${hours}h ${minutes}m';
  }
  
  /// Sleep efficiency percentage
  @ignore
  double get sleepEfficiency {
    final timeInBedMinutes = timeInBed.inMinutes;
    if (timeInBedMinutes <= 0) return 0;
    return ((totalSleepMinutes / timeInBedMinutes) * 100).clamp(0, 100).toDouble();
  }
  
  /// Quality rating as text
  @ignore
  String get qualityRating {
    if (sleepQuality >= 80) return 'Excellent';
    if (sleepQuality >= 60) return 'Good';
    if (sleepQuality >= 40) return 'Fair';
    if (sleepQuality >= 20) return 'Poor';
    return 'Very Poor';
  }
  
  /// Quality color
  @ignore
  int get qualityColor {
    if (sleepQuality >= 80) return 0xFF00FF88;
    if (sleepQuality >= 60) return 0xFF00F5FF;
    if (sleepQuality >= 40) return 0xFFFFD700;
    if (sleepQuality >= 20) return 0xFFFF9500;
    return 0xFFFF3366;
  }
}

/// Sleep cycle phases — the single phase enum shared by the tracking service,
/// the detector and the UI (#42).
///
/// Only phases actigraphy can actually observe are represented. REM is not
/// one of them: movement alone cannot identify REM sleep, so movement in the
/// middle of the range is reported as light sleep (#153).
enum SleepPhase {
  /// Not enough data yet (detector warm-up, or right after a data gap).
  unknown,
  awake,
  light,
  deep;

  /// Movement above this is awake / tossing-and-turning (#62).
  static const double awakeThreshold = 1.5;

  /// Movement above this (and at most [awakeThreshold]) is light sleep.
  static const double lightThreshold = 0.8;

  /// Classifies an averaged movement sample using the shared thresholds.
  /// Negative or NaN values mean "no data" and yield [unknown].
  static SleepPhase fromMovement(double movement) {
    if (movement.isNaN || movement < 0) return SleepPhase.unknown;
    if (movement > awakeThreshold) return SleepPhase.awake;
    if (movement > lightThreshold) return SleepPhase.light;
    return SleepPhase.deep;
  }
}

extension SleepPhaseExtension on SleepPhase {
  String get displayName {
    switch (this) {
      case SleepPhase.unknown:
        return 'Unknown';
      case SleepPhase.awake:
        return 'Awake';
      case SleepPhase.light:
        return 'Light Sleep';
      case SleepPhase.deep:
        return 'Deep Sleep';
    }
  }

  int get color {
    switch (this) {
      case SleepPhase.unknown:
        return 0xFF8E8E93;
      case SleepPhase.awake:
        return 0xFFFF3366;
      case SleepPhase.light:
        return 0xFF00F5FF;
      case SleepPhase.deep:
        return 0xFF6366F1;
    }
  }
}
