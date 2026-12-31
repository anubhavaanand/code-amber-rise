import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/alarm.dart';
import '../models/alarm_stats.dart';
import '../models/persona_preset.dart';
import '../missions/math_mission.dart';
import '../missions/shake_mission.dart';
import '../missions/memory_mission.dart';
import '../missions/typing_mission.dart';
import '../missions/barcode_mission.dart';
import '../missions/photo_mission.dart';
import '../missions/walking_mission.dart';
import '../missions/squat_mission.dart';
import '../services/alarm_service.dart';
import '../services/preset_service.dart';
import '../theme/app_theme.dart';
import '../widgets/rise_ui.dart';

class AlarmRingScreen extends StatefulWidget {
  final Map<String, dynamic>? initialData;
  
  const AlarmRingScreen({Key? key, this.initialData}) : super(key: key);

  @override
  State<AlarmRingScreen> createState() => _AlarmRingScreenState();
}

class _AlarmRingScreenState extends State<AlarmRingScreen> {
  late int _alarmId;
  late MissionType _missionType;

  /// The alarm's own difficulty, before the morning friction dial is applied.
  late int _baseDifficulty;

  /// The effective difficulty for this ring, adjusted by [Friction] (#122).
  late int _difficulty;

  /// True once the friction dial has loaded, so starting the mission cannot
  /// race the async load and use the wrong difficulty (#122).
  bool _configLoaded = false;

  /// The occurrence that rang. For a smart alarm this can be before the
  /// nominal time, so re-arming skips this occurrence rather than the clock.
  DateTime? _firedAt;
  bool _missionStarted = false;
  bool _initialized = false;
  int _snoozeCount = 0;
  int _maxSnoozes = 3;
  int _snoozeDurationMinutes = 5;
  String? _missionData;
  bool _showMotivationalQuote = false;
  String? _quote;

  /// When the mission became visible, so completion time can be recorded.
  DateTime? _missionShownAt;
  int _missionAttempts = 0;
  
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    
    if (_initialized) return;
    _initialized = true;
    
    // Get alarm data from widget or route arguments
    Map<String, dynamic>? args = widget.initialData;
    if (args == null) {
      final routeArgs = ModalRoute.of(context)?.settings.arguments;
      if (routeArgs is Map<String, dynamic>) {
        args = routeArgs;
      }
    }
    
    _alarmId = args?['alarmId'] ?? 0;
    _missionType = _parseMissionType(args?['missionType'] ?? 'math');
    _baseDifficulty = (args?['difficulty'] as int? ?? 3).clamp(1, 5);
    _difficulty = _baseDifficulty;
    final scheduledMs = args?['scheduledTime'];
    if (scheduledMs is int && scheduledMs > 0) {
      _firedAt = DateTime.fromMillisecondsSinceEpoch(scheduledMs);
    }
    
    // Keep screen on
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersive);

    _loadAlarmConfig();
    _applyFriction();
  }

  /// Read the per-alarm snooze settings (and any already-spent snoozes) so
  /// the ring screen honours maxSnoozeCount / snoozeDurationMinutes (#9, #158).
  Future<void> _loadAlarmConfig() async {
    final alarm = await AlarmService.getAlarm(_alarmId);
    if (alarm == null || !mounted) return;
    setState(() {
      _maxSnoozes = alarm.maxSnoozeCount;
      _snoozeDurationMinutes = alarm.snoozeDurationMinutes;
      _snoozeCount = alarm.currentSnoozeCount;
      _missionData = alarm.missionData;
      _showMotivationalQuote = alarm.showMotivationalQuote;
      // Shown on the mission intro when the alarm asks for one (#49).
      _quote = _showMotivationalQuote ? MotivationalQuotes.getRandomQuote() : null;
    });
  }

  /// Apply the persisted morning friction to this ring's difficulty (#122).
  ///
  /// The friction dial scales the ringing difficulty only; the alarm's stored
  /// base difficulty is never mutated. Falls back to normal if the settings
  /// store is unavailable.
  Future<void> _applyFriction() async {
    Friction friction;
    try {
      friction = await PresetService.friction();
    } catch (_) {
      friction = Friction.normal;
    }
    if (!mounted) return;
    setState(() {
      _difficulty = friction.adjustDifficulty(_baseDifficulty);
      _configLoaded = true;
    });
  }

  /// Start the mission, waiting for the friction dial if it has not loaded.
  Future<void> _startMission() async {
    if (!_configLoaded) await _applyFriction();
    if (!mounted) return;
    setState(() {
      _missionStarted = true;
      // Starting the mission is the reference instant for missionSuccessTime (#19).
      _missionShownAt = DateTime.now();
    });
  }
  
  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }
  
  MissionType _parseMissionType(String type) {
    switch (type) {
      case 'shake':
        return MissionType.shake;
      case 'squat':
        return MissionType.squat;
      case 'barcode':
        return MissionType.barcode;
      case 'memory':
        return MissionType.memory;
      case 'typing':
        return MissionType.typing;
      case 'photo':
        return MissionType.photo;
      case 'walking':
        return MissionType.walking;
      default:
        return MissionType.math;
    }
  }
  
  /// A mission attempt was failed and is being retried; count it so the
  /// recorded outcome reflects real attempts (#20, #255).
  void _onMissionAttemptFailed() {
    _missionAttempts++;
  }

  void _onMissionComplete() async {
    final missionSeconds = _missionShownAt == null
        ? 0
        : DateTime.now().difference(_missionShownAt!).inSeconds;
    await _finishAlarm(
      missionSeconds: missionSeconds,
      missionAttempts: _missionAttempts + 1,
    );
  }

  /// Deliberate dismissal from the mission intro (wrong alarm, holiday) (#83).
  ///
  /// Requires an explicit destructive confirmation so it is never accidental;
  /// cancelling keeps the alarm ringing on the mission intro.
  Future<void> _handleDismiss() async {
    final confirmed = await showRiseConfirm(
      context: context,
      title: 'Dismiss alarm?',
      message:
          "This turns the alarm off without completing the mission. You won't be woken again.",
      cancelLabel: 'Keep ringing',
      confirmLabel: 'Dismiss',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await _finishAlarm(
      missionSeconds: 0,
      missionAttempts: _missionAttempts,
      notes: 'dismissed without mission',
      successMessage: 'Alarm dismissed',
    );
  }

  /// Shared dismissal path: stop the alarm, record the outcome, run the
  /// wake-up check, re-arm/retire the alarm and reset the snooze cycle.
  Future<void> _finishAlarm({
    required int missionSeconds,
    required int missionAttempts,
    String? notes,
    String successMessage = '✅ Alarm dismissed! Stay awake...',
  }) async {
    // Stop the alarm sound. If the native stop fails the ring screen must stay
    // up rather than dismiss while the alarm keeps playing (#164).
    try {
      await AlarmService.stopAlarm();
    } catch (e) {
      if (mounted) {
        showRiseToast(
          context,
          'Could not stop the alarm. Try again.',
          icon: CupertinoIcons.exclamationmark_triangle_fill,
          color: AppColors.error,
        );
      }
      return;
    }

    // Record the outcome. Nothing wrote AlarmStats before, so the stats
    // screen and the You-tab streak had no data to read. A failed write is
    // surfaced instead of being swallowed (#156); the alarm is already
    // stopped, so dismissal still proceeds.
    try {
      await AlarmService.recordOutcome(
        alarmId: _alarmId,
        scheduledTime: DateTime.now().subtract(Duration(seconds: missionSeconds)),
        snoozeCount: _snoozeCount,
        missionAttempts: missionAttempts,
        missionSeconds: missionSeconds,
        dismissed: true,
        missionType: _missionType.name,
        notes: notes,
      );
    } catch (e) {
      if (mounted) {
        showRiseToast(
          context,
          'Could not save this wake-up to your stats.',
          icon: CupertinoIcons.exclamationmark_triangle_fill,
          color: AppColors.error,
        );
      }
    }
    // Schedule wake-up verification (only when the alarm asks for it).
    final alarm = await AlarmService.getAlarm(_alarmId);
    if (alarm?.wakeUpCheckEnabled ?? false) {
      await AlarmService.scheduleWakeUpCheck(
        alarmId: _alarmId,
        missionType: _missionType.name,
        difficulty: _difficulty,
      );
    }

    // Re-arm a repeating alarm for its next occurrence (or retire a one-time
    // alarm). AlarmManager schedules are one-shot, so nothing else does this.
    await AlarmService.rearmAfterDismiss(_alarmId, firedAt: _firedAt);
    // A dismissed alarm starts its next cycle with no snoozes spent (#158).
    await AlarmService.setSnoozeCount(_alarmId, 0);
    
    // Show success message
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(successMessage),
          backgroundColor: AppColors.success,
        ),
      );
      
      // Return to home
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    // The alarm is ringing: the system back button must not escape the mission
    // while the alarm is still active (#18). Snooze and mission completion pop
    // the route programmatically, which PopScope does not block.
    return PopScope(
      canPop: false,
      child: _buildRingBody(),
    );
  }

  Widget _buildRingBody() {
    if (!_missionStarted) {
      return _buildMissionIntro();
    }

    // Show the appropriate mission
    switch (_missionType) {
      case MissionType.math:
        return MathMission(
          difficulty: _difficulty,
          onComplete: _onMissionComplete,
          onAttemptFailed: _onMissionAttemptFailed,
        );
        
      case MissionType.shake:
        return ShakeMission(
          difficulty: _difficulty,
          onComplete: _onMissionComplete,
        );
        
      case MissionType.memory:
        return MemoryMission(
          difficulty: _difficulty,
          onComplete: _onMissionComplete,
          onAttemptFailed: _onMissionAttemptFailed,
        );
        
      case MissionType.typing:
        return TypingMission(
          difficulty: _difficulty,
          onComplete: _onMissionComplete,
          onAttemptFailed: _onMissionAttemptFailed,
        );
        
      case MissionType.barcode:
        return BarcodeMission(
          difficulty: _difficulty,
          onComplete: _onMissionComplete,
          missionData: _missionData,
          onBarcodeRegistered: (code) {
            unawaited(AlarmService.setBarcodeTarget(_alarmId, code));
          },
          onAttemptFailed: _onMissionAttemptFailed,
        );
        
      case MissionType.photo:
        return PhotoMission(
          difficulty: _difficulty,
          onComplete: _onMissionComplete,
          onAttemptFailed: _onMissionAttemptFailed,
        );
        
      case MissionType.walking:
        return WalkingMission(
          difficulty: _difficulty,
          onComplete: _onMissionComplete,
        );
        
      case MissionType.squat:
        return SquatMission(
          difficulty: _difficulty,
          onComplete: _onMissionComplete,
        );
    }
  }
  
  Widget _buildMissionIntro() {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Mission icon
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [
                      AppColors.primary,
                      AppColors.primary,
                    ],
                  ),
                ),
                child: Center(
                  child: Text(
                    _missionType.icon,
                    style: const TextStyle(fontSize: 60),
                  ),
                ),
              ),
              
              const SizedBox(height: 40),
              
              // Mission title
              Text(
                'Wake Up!',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 48,
                  fontWeight: FontWeight.bold,
                ),
              ),
              
              const SizedBox(height: 16),
              
              // Mission description
              Text(
                _missionType.displayName,
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                ),
              ),
              
              const SizedBox(height: 12),
              
              Text(
                _missionType.description,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.6),
                  fontSize: 16,
                ),
                textAlign: TextAlign.center,
              ),
              
              if (_quote != null) ...[
                const SizedBox(height: 24),
                Text(
                  _quote!,
                  style: TextStyle(
                    color: AppColors.onSurfaceVariant,
                    fontSize: 16,
                    fontStyle: FontStyle.italic,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],

              const SizedBox(height: 60),
              
              // Difficulty indicator
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (index) {
                  return Icon(
                    index < _difficulty ? Icons.star : Icons.star_border,
                    color: const Color(0xFFFFD700),
                    size: 32,
                  );
                }),
              ),
              
              const SizedBox(height: 60),
              
              // Start button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _startMission,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.background,
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    'Start Mission',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              
              // Snooze button (limited snoozes)
              if (_snoozeCount < _maxSnoozes) ...[
                const SizedBox(height: 16),
                TextButton(
                  onPressed: _handleSnooze,
                  child: Text(
                    'Snooze ($_snoozeDurationMinutes min) - ${_maxSnoozes - _snoozeCount} left',
                    style: TextStyle(
                      // onSurfaceVariant (~70% white) instead of 50% white:
                      // the only way out of the mission must meet WCAG AA
                      // contrast on the dark background (#168).
                      color: AppColors.onSurfaceVariant,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],

              // Deliberate dismissal for a wrong alarm or a holiday (#83).
              // Always available, even after snoozes are used up.
              const SizedBox(height: 4),
              TextButton(
                onPressed: _handleDismiss,
                child: Text(
                  'Dismiss alarm',
                  style: TextStyle(
                    color: AppColors.onSurfaceVariant,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  
  void _handleSnooze() async {
    if (_snoozeCount >= _maxSnoozes) return;
    
    final snoozeDuration = _snoozeDurationMinutes;
    _snoozeCount++;
    await AlarmService.setSnoozeCount(_alarmId, _snoozeCount);

    // Stop current alarm; keep the screen up if the native stop fails (#164).
    try {
      await AlarmService.stopAlarm();
    } catch (e) {
      _snoozeCount--;
      await AlarmService.setSnoozeCount(_alarmId, _snoozeCount);
      if (mounted) {
        showRiseToast(
          context,
          'Could not stop the alarm. Try again.',
          icon: CupertinoIcons.exclamationmark_triangle_fill,
          color: AppColors.error,
        );
      }
      return;
    }

    // Repeating alarms still need tomorrow's occurrence armed.
    await AlarmService.rearmAfterSnooze(_alarmId, firedAt: _firedAt);

    // Record the snooze so the stats have a count; surface a lost write (#156).
    try {
      await AlarmService.recordOutcome(
        alarmId: _alarmId,
        scheduledTime: DateTime.now().add(Duration(minutes: snoozeDuration)),
        snoozeCount: _snoozeCount,
        missionAttempts: _missionAttempts,
        missionSeconds: 0,
        dismissed: false,
        missionType: _missionType.name,
        notes: 'snoozed',
      );
    } catch (e) {
      if (mounted) {
        showRiseToast(
          context,
          'Could not save this snooze to your stats.',
          icon: CupertinoIcons.exclamationmark_triangle_fill,
          color: AppColors.error,
        );
      }
    }
    // Schedule the snooze ring through AlarmManager so it survives the app
    // being backgrounded or killed before it fires.
    final snoozeTime = DateTime.now().add(Duration(minutes: snoozeDuration));
    final alarm = await AlarmService.getAlarm(_alarmId);
    await AlarmService.scheduleSnooze(
      alarmId: _alarmId,
      triggerTime: snoozeTime,
      missionType: _missionType.name,
      difficulty: _difficulty,
      gentleEnabled: alarm?.gentleWakeEnabled ?? false,
      gentleDurationMs: (alarm?.gentleWakeDurationSeconds ?? 0) * 1000,
    );
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('⏰ Alarm snoozed for $snoozeDuration minutes'),
          backgroundColor: const Color(0xFFFF9800),
        ),
      );
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }
}
