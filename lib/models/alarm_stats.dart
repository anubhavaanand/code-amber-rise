import 'dart:math';

import 'package:isar/isar.dart';

part 'alarm_stats.g.dart';

/// Track alarm usage statistics - PREMIUM FEATURE (FREE!)
@Collection()
class AlarmStats {
  Id id = Isar.autoIncrement;
  
  @Index()
  late DateTime date;
  late int alarmId;
  late DateTime scheduledTime;
  late DateTime? actualWakeTime;
  late int snoozeCount;
  late int missionAttempts;
  @Name('missionSuccessTime')
  late int missionDurationSeconds; // seconds to complete mission
  late bool dismissed;
  late String missionType;
  late String? notes;
  
  AlarmStats();
  
  factory AlarmStats.create({
    required int alarmId,
    required DateTime scheduledTime,
  }) {
    return AlarmStats()
      ..date = DateTime.now()
      ..alarmId = alarmId
      ..scheduledTime = scheduledTime
      ..actualWakeTime = null
      ..snoozeCount = 0
      ..missionAttempts = 0
      ..missionDurationSeconds = 0
      ..dismissed = false
      ..missionType = ''
      ..notes = null;
  }
  
  @ignore
  int get wakeDelay {
    if (actualWakeTime == null) return 0;
    // A smart-alarm early fire happens before scheduledTime; waking early is
    // not a negative delay (#47), and averages must not be pulled down by it
    // (#58).
    final minutes = actualWakeTime!.difference(scheduledTime).inMinutes;
    return minutes < 0 ? 0 : minutes;
  }
}

/// Motivational quotes - FREE!
class MotivationalQuotes {
  static const List<String> quotes = [
    "The early bird catches the worm. 🐦",
    "Every morning brings new potential. ☀️",
    "Rise and grind! 💪",
    "Today is a new opportunity. 🌟",
    "Your future self will thank you. ⏰",
    "Discipline beats motivation. 🔥",
    "Small steps lead to big changes. 👣",
    "Make today count! 📈",
    "You're stronger than your snooze button. 💪",
    "Success starts with waking up. 🚀",
    "Embrace the morning, own the day. 🌅",
    "Champions wake up early. 🏆",
    "The world awaits. Get up! 🌍",
    "Your dreams won't work unless you do. 💭",
    "Rise up, start fresh, see the bright opportunity. ✨",
    "Every sunrise is a second chance. 🌄",
    "Be stronger than your excuses. 💯",
    "Wake up with determination, go to bed with satisfaction. 🎯",
    "The secret of getting ahead is getting started. 🏃",
    "Today's actions become tomorrow's habits. 🔄",
  ];
  
  /// A random quote. Pass [random] to make it deterministic in tests (#49).
  static String getRandomQuote({Random? random}) {
    final rng = random ?? Random();
    return quotes[rng.nextInt(quotes.length)];
  }
  
  static String getQuoteOfTheDay() {
    final dayOfYear = DateTime.now().difference(DateTime(DateTime.now().year, 1, 1)).inDays;
    return quotes[dayOfYear % quotes.length];
  }
}

/// Nap presets - PREMIUM (FREE!)
class NapPresets {
  static const Map<String, int> presets = {
    'Power Nap': 20,
    'Short Rest': 30,
    'Deep Rest': 45,
    'Full Cycle': 90,
    'Extended Rest': 120,
  };
  
  static String getDescription(String name) {
    switch (name) {
      case 'Power Nap':
        return 'Quick energy boost without deep sleep';
      case 'Short Rest':
        return 'Light sleep for refreshment';
      case 'Deep Rest':
        return 'Includes some deep sleep phases';
      case 'Full Cycle':
        return 'Complete sleep cycle with REM';
      case 'Extended Rest':
        return 'Two full sleep cycles';
      case 'Custom':
        return 'Custom nap length you choose';
      default:
        return '';
    }
  }
}
