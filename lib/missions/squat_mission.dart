import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
import '../theme/app_theme.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'mission_utils.dart';

/// Orientation-independent squat detector based on acceleration magnitude.
///
/// Raw axis values depend on how the phone is held; the magnitude deviation
/// from gravity (`|a| - 9.81`) is rotation-invariant. Going down dips the
/// magnitude, the bottom is a recovery from that dip, and standing back up
/// spikes it above gravity.
class SquatDetector {
  static const double gravity = 9.80665;
  static const double downThreshold = -1.5;
  static const double upThreshold = 1.5;
  static const double bottomRecovery = 1.0;
  static const int minSquatIntervalMs = 800;

  bool _isGoingDown = false;
  bool _isAtBottom = false;
  double _minDeviation = 0;
  DateTime? _lastSquatTime;

  bool get isGoingDown => _isGoingDown;
  bool get isAtBottom => _isAtBottom;

  /// Feeds one accelerometer sample. Returns true when a squat completes.
  bool addSample({
    required double x,
    required double y,
    required double z,
    required DateTime time,
  }) {
    final magnitude = sqrt(x * x + y * y + z * z);
    final deviation = magnitude - gravity;
    final last = _lastSquatTime;
    final sinceLast = last == null
        ? minSquatIntervalMs + 1
        : time.difference(last).inMilliseconds;

    // Phase 1: Going down (magnitude dips below gravity).
    if (!_isGoingDown && deviation < downThreshold) {
      _isGoingDown = true;
      _isAtBottom = false;
      _minDeviation = deviation;
    }

    // Track the deepest point of the descent.
    if (_isGoingDown && deviation < _minDeviation) {
      _minDeviation = deviation;
    }

    // Phase 2: At bottom (magnitude recovers from the deepest dip).
    if (_isGoingDown && !_isAtBottom && deviation > _minDeviation + bottomRecovery) {
      _isAtBottom = true;
    }

    // Phase 3: Going up (magnitude spikes above gravity).
    if (_isAtBottom && deviation > upThreshold && sinceLast > minSquatIntervalMs) {
      _isGoingDown = false;
      _isAtBottom = false;
      _minDeviation = 0;
      _lastSquatTime = time;
      return true;
    }
    return false;
  }
}

/// SquatMission - A simplified squat detection mission using accelerometer
/// Note: For full pose detection, integrate google_mlkit_pose_detection
/// This version uses accelerometer to detect up/down motion patterns
class SquatMission extends StatefulWidget {
  final int difficulty; // 1-5
  final VoidCallback onComplete;
  
  const SquatMission({
    Key? key,
    required this.difficulty,
    required this.onComplete,
  }) : super(key: key);

  @override
  State<SquatMission> createState() => _SquatMissionState();
}

class _SquatMissionState extends State<SquatMission> {
  int _squatCount = 0;
  late int _targetSquats;
  StreamSubscription? _accelerometerSubscription;
  final SquatDetector _detector = SquatDetector();
  bool _completed = false;
  
  @override
  void initState() {
    super.initState();
    
    // Calculate target squats based on difficulty (3-15 squats)
    _targetSquats = 3 + (clampMissionDifficulty(widget.difficulty) - 1) * 3;
    
    _startListening();
  }
  
  @override
  void dispose() {
    _accelerometerSubscription?.cancel();
    super.dispose();
  }
  
  void _startListening() {
    _accelerometerSubscription = accelerometerEventStream().listen((AccelerometerEvent event) {
      if (_completed) return;

      final wasGoingDown = _detector.isGoingDown;
      final wasAtBottom = _detector.isAtBottom;
      final squatCompleted = _detector.addSample(
        x: event.x,
        y: event.y,
        z: event.z,
        time: DateTime.now(),
      );
      final stateChanged = wasGoingDown != _detector.isGoingDown ||
          wasAtBottom != _detector.isAtBottom;

      if (!mounted) return;
      if (squatCompleted) {
        setState(() {
          _squatCount++;
        });

        // Check if mission complete
        if (_squatCount >= _targetSquats) {
          _completed = true;
          _accelerometerSubscription?.cancel();
          widget.onComplete();
        }
      } else if (stateChanged) {
        setState(() {});
      }
    });
  }

  double get _progress => missionProgress(_squatCount, _targetSquats);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Title
              const Text(
                '🏋️ Do Squats!',
                style: TextStyle(
                  color: AppColors.onSurface,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              )
                  .animate(onPlay: (controller) => controller.repeat())
                  .shimmer(duration: 2000.ms),
              
              const SizedBox(height: 16),
              
              Text(
                'Hold your phone and do squats',
                style: TextStyle(
                  color: AppColors.onSurfaceVariant,
                  fontSize: 16,
                ),
                textAlign: TextAlign.center,
              ),
              
              const SizedBox(height: 60),
              
              // Circular progress with squat counter
              Stack(
                alignment: Alignment.center,
                children: [
                  // Background circle with glow
                  Container(
                    width: 280,
                    height: 280,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.surface,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: _progress * 0.3),
                          blurRadius: 40,
                          spreadRadius: 10,
                        ),
                      ],
                    ),
                  ),
                  
                  // Progress circle
                  SizedBox(
                    width: 260,
                    height: 260,
                    child: CircularProgressIndicator(
                      value: _progress,
                      strokeWidth: 12,
                      backgroundColor: AppColors.onSurfaceGhost,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        Color.lerp(
                          AppColors.primary,
                          AppColors.success,
                          _progress,
                        )!,
                      ),
                    ),
                  ),
                  
                  // Counter and icon
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '🏋️',
                        style: const TextStyle(fontSize: 48),
                      )
                          .animate(
                            onPlay: (controller) => controller.repeat(),
                          )
                          .scaleXY(
                            begin: 1.0,
                            end: 1.2,
                            duration: 500.ms,
                          )
                          .then()
                          .scaleXY(
                            begin: 1.2,
                            end: 1.0,
                            duration: 500.ms,
                          ),
                      const SizedBox(height: 8),
                      Text(
                        '$_squatCount',
                        style: const TextStyle(
                          color: AppColors.onSurface,
                          fontSize: 72,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'of $_targetSquats squats',
                        style: TextStyle(
                          color: AppColors.onSurfaceVariant,
                          fontSize: 18,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              
              const SizedBox(height: 60),
              
              // Instructions
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.error.withValues(alpha: 0.2),
                      AppColors.primary.withValues(alpha: 0.2),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    const Text(
                      'How to do it:',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '1. Hold phone in your hand\n'
                      '2. Stand up straight\n'
                      '3. Squat down and stand back up\n'
                      '4. Repeat until complete',
                      style: TextStyle(
                        color: AppColors.onSurfaceVariant,
                        fontSize: 14,
                        height: 1.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
              
              const SizedBox(height: 24),
              
              // Status indicator
              AnimatedContainer(
                duration: AppMotion.adapt(context, AppMotion.medium),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                decoration: BoxDecoration(
                  color: _detector.isGoingDown
                      ? AppColors.primary.withValues(alpha: 0.3)
                      : _detector.isAtBottom
                          ? AppColors.primary.withValues(alpha: 0.3)
                          : AppColors.surface,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _detector.isAtBottom
                      ? '⬆️ Now stand up!'
                      : _detector.isGoingDown
                          ? '⬇️ Going down...'
                          : '🧍 Start squatting',
                  style: const TextStyle(
                    color: AppColors.onSurface,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              
              const SizedBox(height: 16),
              
              // Progress bar
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: _progress,
                  minHeight: 8,
                  backgroundColor: AppColors.onSurfaceGhost,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    Color.lerp(
                      AppColors.primary,
                      AppColors.success,
                      _progress,
                    )!,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
