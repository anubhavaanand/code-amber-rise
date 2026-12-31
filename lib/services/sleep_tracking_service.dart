import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:isar/isar.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/sleep_record.dart';

/// Service that manages automatic and manual sleep tracking.
///
/// Responsibilities:
/// - Persist user settings (bedtime, auto-tracking flag, bedtime-reminder flag).
/// - Collect accelerometer data and estimate sleep phases.
/// - Auto-detect sleep onset when the app is backgrounded during the bedtime
///   window and the phone is stationary for ≥15 minutes.
/// - Persist completed [SleepRecord]s to the Isar database.
/// - Expose live tracking state via [stateStream].
/// Sessions shorter than this are discarded instead of saved (#155).
const int minRecordedSessionSeconds = 60;

class SleepTrackingService {
  static SleepTrackingService? _instance;

  /// Returns the singleton instance.  Must call [initialize] first.
  static SleepTrackingService get instance {
    assert(_instance != null, 'SleepTrackingService.initialize() not called');
    return _instance!;
  }

  /// The singleton if it has been initialised, else null. Screens that can be
  /// shown before the service is ready (e.g. widget tests) use this.
  static SleepTrackingService? get maybeInstance => _instance;

  final Isar _isar;

  // ── Settings ──────────────────────────────────────────────────────────────
  bool _autoSleepTrackingEnabled = false;
  bool _bedtimeReminderEnabled = false;
  TimeOfDay _bedtime = const TimeOfDay(hour: 22, minute: 0);

  // ── Accelerometer thresholds & constants ─────────────────────────────────

  /// Minimum movement magnitude (m/s²) below which the device is considered
  /// stationary.  Calibrated empirically against a resting phone on a mattress.
  static const double _stationaryThreshold = 0.05;

  /// A tracking bucket spans this much wall-clock time, regardless of the
  /// sensor's update rate. sensors_plus delivers ~5 Hz by default, so a
  /// sample-count bucket would be twice as long as intended (#38); timing the
  /// bucket keeps the hypnogram's 10-minute axis correct.
  static const Duration _bucketDuration = Duration(minutes: 10);

  // Sleep-phase movement thresholds (m/s² delta between consecutive samples):
  //   > 1.5  → clearly awake / tossing-and-turning
  //   > 0.8  → light sleep (some movement)
  //   > 0.3  → REM sleep (occasional small movements)
  //   ≤ 0.3  → deep sleep (very little movement)
  static const double _awakeThreshold = 1.5;
  static const double _lightSleepThreshold = 0.8;
  static const double _remSleepThreshold = 0.3;

  // ── Active-tracking state ─────────────────────────────────────────────────
  bool _isTracking = false;
  bool _isAutoTracking = false;
  DateTime? _bedTime;

  StreamSubscription? _accelerometerSub;
  Timer? _autoDetectTimer;

  // Accelerometer accumulators
  /// Nullable so the first sample seeds the baseline without counting the
  /// ~9.8 m/s² gravity step as movement (#39).
  double? _lastMagnitude;
  double _movementSum = 0;
  int _movementSampleCount = 0;
  double _currentMovement = 0;

  /// Wall-clock start of the current bucket. Buckets are timed rather than
  /// counted so the 10-minute phase axis stays correct at any sensor rate
  /// (#38): sensors_plus delivers ~5 Hz by default, not the 10 Hz assumed by
  /// a fixed sample count.
  DateTime _bucketStart = DateTime.now();

  // Collected sleep data
  final List<double> _movementData = [];
  final List<SleepPhase> _sleepPhases = [];

  // Auto-detect accumulators (used before tracking officially begins)
  double _detectMovementSum = 0;
  int _detectSampleCount = 0;

  /// When the current stationary streak began; null when not stationary.
  /// Anchors both the ≥15-minute auto-start and the detected bed time (#146).
  DateTime? _stationarySince;

  /// Wall-clock start of the current detection window. Elapsed time is measured
  /// against real timestamps so Doze-throttled timer ticks cannot over- or
  /// under-count stationary minutes (#147).
  DateTime _detectWindowStart = DateTime.now();
  StreamSubscription? _detectAccelSub;

  // ── State stream ──────────────────────────────────────────────────────────
  final _stateController =
      StreamController<SleepTrackingState>.broadcast();

  /// Stream of [SleepTrackingState] updates, suitable for StreamBuilder widgets.
  Stream<SleepTrackingState> get stateStream => _stateController.stream;

  SleepTrackingService._(this._isar);

  // ── Lifecycle ──────────────────────────────────────────────────────────────

  /// Create and initialise the singleton.  Must be called once at app start.
  ///
  /// Idempotent (#149): if a service already exists it is returned as-is
  /// rather than replaced, so a second call cannot orphan the previous
  /// instance's subscriptions, timer and stream controller.
  static Future<SleepTrackingService> initialize(Isar isar) async {
    final existing = _instance;
    if (existing != null) return existing;
    _instance = SleepTrackingService._(isar);
    await _instance!._loadSettings();
    return _instance!;
  }

  /// The configured bedtime, falling back to the 22:00 default before the
  /// service is initialised (e.g. in isolated widget tests).
  static TimeOfDay get configuredBedtime =>
      _instance?._bedtime ?? const TimeOfDay(hour: 22, minute: 0);

  /// Release resources.
  void dispose() {
    _accelerometerSub?.cancel();
    _detectAccelSub?.cancel();
    _autoDetectTimer?.cancel();
    _stateController.close();
    _instance = null;
  }

  // ── Getters ───────────────────────────────────────────────────────────────

  bool get isTracking => _isTracking;
  bool get isAutoTracking => _isAutoTracking;
  bool get autoSleepTrackingEnabled => _autoSleepTrackingEnabled;
  bool get bedtimeReminderEnabled => _bedtimeReminderEnabled;
  TimeOfDay get bedtime => _bedtime;
  DateTime? get bedTime => _bedTime;
  double get currentMovement => _currentMovement;

  // ── Settings persistence ──────────────────────────────────────────────────

  /// Build a [TimeOfDay] from stored prefs, clamping out-of-range values so a
  /// truncated or legacy SharedPreferences backup cannot crash app startup.
  ///
  /// Defaults match a typical bedtime of 22:00 when either field is missing.
  @visibleForTesting
  static TimeOfDay bedtimeFromStored({int? hour, int? minute}) {
    return TimeOfDay(
      hour: (hour ?? 22).clamp(0, 23),
      minute: (minute ?? 0).clamp(0, 59),
    );
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _autoSleepTrackingEnabled =
        prefs.getBool('auto_sleep_tracking') ?? false;
    _bedtimeReminderEnabled =
        prefs.getBool('bedtime_reminder') ?? false;
    final hour = prefs.getInt('bedtime_hour');
    final minute = prefs.getInt('bedtime_minute');
    _bedtime = bedtimeFromStored(hour: hour, minute: minute);
  }

  /// Persist updated settings.  Pass only the fields you want to change.
  Future<void> saveSettings({
    bool? autoSleepTracking,
    bool? bedtimeReminder,
    TimeOfDay? bedtime,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    if (autoSleepTracking != null) {
      _autoSleepTrackingEnabled = autoSleepTracking;
      await prefs.setBool('auto_sleep_tracking', autoSleepTracking);
    }
    if (bedtimeReminder != null) {
      _bedtimeReminderEnabled = bedtimeReminder;
      await prefs.setBool('bedtime_reminder', bedtimeReminder);
    }
    if (bedtime != null) {
      _bedtime = bedtime;
      await prefs.setInt('bedtime_hour', bedtime.hour);
      await prefs.setInt('bedtime_minute', bedtime.minute);
    }
  }

  // ── Tracking control ──────────────────────────────────────────────────────

  /// Start sleep tracking.
  ///
  /// [auto] – true when started by the auto-detection path.
  /// [detectedBedTime] – estimated actual bed-time when started automatically
  ///   (may be earlier than "now" if stationary for several minutes).
  void startTracking({bool auto = false, DateTime? detectedBedTime}) {
    if (_isTracking) return;

    _stopAutoDetection();

    _isTracking = true;
    _isAutoTracking = auto;
    _bedTime = detectedBedTime ?? DateTime.now();

    _movementData.clear();
    _sleepPhases.clear();
    _movementSum = 0;
    _movementSampleCount = 0;
    _currentMovement = 0;
    _lastMagnitude = null;
    _bucketStart = DateTime.now();

    _startAccelerometer();

    _emitState(
      SleepTrackingState(
        isTracking: true,
        isAutoTracking: auto,
        bedTime: _bedTime,
        currentPhase: SleepPhase.awake,
        currentMovement: 0,
      ),
    );
  }

  /// Stop tracking, build a [SleepRecord], save it and return it.
  Future<SleepRecord?> stopTracking() async {
    if (!_isTracking || _bedTime == null) return null;

    final wakeTime = DateTime.now();

    _accelerometerSub?.cancel();
    _accelerometerSub = null;

    _isTracking = false;
    _isAutoTracking = false;

    // A session that lasted only seconds (accidental start/stop, or the app
    // was closed right after opening tracking) is noise, not a night's sleep;
    // don't pollute history and averages with it (#155).
    if (wakeTime.difference(_bedTime!).inSeconds < minRecordedSessionSeconds) {
      _emitState(const SleepTrackingState(isTracking: false));
      return null;
    }

    // Flush any partial 10-minute window
    if (_movementSampleCount > 0) {
      final avg = _movementSum / _movementSampleCount;
      _movementData.add(avg);
      _addPhase(avg);
    }

    final record = _buildRecord(wakeTime);

    await _isar.writeTxn(() async {
      await _isar.sleepRecords.put(record);
    });

    _emitState(const SleepTrackingState(isTracking: false));
    return record;
  }

  // ── App-lifecycle hooks ───────────────────────────────────────────────────

  /// Call when the app enters the background.
  ///
  /// If auto-sleep-tracking is enabled and the current time falls within
  /// the configured bedtime window, begin monitoring for sleep onset.
  void onAppBackground() {
    if (_autoSleepTrackingEnabled && !_isTracking && isInBedtimeWindow) {
      _startAutoDetection();
    }
  }

  /// Call when the app returns to the foreground.
  void onAppForeground() {
    _stopAutoDetection();
  }

  // ── Bedtime window helper ─────────────────────────────────────────────────

  /// Returns true if the current time is within ±2 hours of the set bedtime.
  ///
  /// Uses modular arithmetic so the window wraps correctly around midnight.
  /// Example: bedtime = 23:00, window = [21:00, 01:00].
  bool get isInBedtimeWindow {
    final now = TimeOfDay.now();
    final nowMin = now.hour * 60 + now.minute;
    final bedMin = _bedtime.hour * 60 + _bedtime.minute;
    // Forward distance from bedtime to now in the 24-hour cycle.
    final diff = ((nowMin - bedMin) % (24 * 60) + (24 * 60)) % (24 * 60);
    // Within 2 hours before bedtime (diff ≥ 22*60) or 2 hours after (diff ≤ 120).
    return diff <= 120 || diff >= (24 * 60) - 120;
  }

  // ── Auto-detection ────────────────────────────────────────────────────────

  void _startAutoDetection() {
    _detectMovementSum = 0;
    _detectSampleCount = 0;
    _stationarySince = null;
    _detectWindowStart = DateTime.now();
    double? lastMag;

    _detectAccelSub = accelerometerEventStream().listen((event) {
      final mag = sqrt(
        event.x * event.x + event.y * event.y + event.z * event.z,
      );
      // Seed the baseline on the first sample; |9.8 - 0| is gravity, not
      // movement, and would bias the stationary average (#39).
      if (lastMag != null) {
        _detectMovementSum += (mag - lastMag!).abs();
      }
      lastMag = mag;
      _detectSampleCount++;
    });

    // Check every 5 minutes whether the device has been stationary. Stationary
    // time is measured against real window timestamps, not a per-tick guess, so
    // Doze-throttled ticks cannot over- or under-count (#147).
    _autoDetectTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      final now = DateTime.now();
      final windowStart = _detectWindowStart;
      _detectWindowStart = now;

      if (_detectSampleCount == 0) return;
      final avg = _detectMovementSum / _detectSampleCount;
      _detectMovementSum = 0;
      _detectSampleCount = 0;

      final result = evaluateStationaryWindow(
        windowAverageMovement: avg,
        windowStart: windowStart,
        now: now,
        streakStart: _stationarySince,
      );
      _stationarySince = result.streakStart;
      // The bed time is captured from the streak result before stopping, so it
      // is the real onset (~15 min ago), not "now" (#146).
      final bedTime = result.bedTime;
      if (bedTime != null) {
        _stopAutoDetection();
        startTracking(auto: true, detectedBedTime: bedTime);
      }
    });
  }

  /// Decides whether a stationary detection window continues, breaks, or reaches
  /// the auto-start threshold, and the bed time to record when it does.
  ///
  /// Pure and timestamp-driven so it is unit-testable (#146, #147):
  ///  - a moving window ([windowAverageMovement] ≥ threshold) breaks the streak;
  ///  - a stationary window anchors the streak at its start and measures elapsed
  ///    time from real timestamps rather than adding a fixed 5 minutes per tick;
  ///  - once the streak is ≥15 minutes, [bedTime] is the streak onset.
  @visibleForTesting
  static ({DateTime? streakStart, DateTime? bedTime}) evaluateStationaryWindow({
    required double windowAverageMovement,
    required DateTime windowStart,
    required DateTime now,
    required DateTime? streakStart,
  }) {
    const thresholdMinutes = 15;

    if (windowAverageMovement >= _stationaryThreshold) {
      // Moving: the streak is broken.
      return (streakStart: null, bedTime: null);
    }

    // Stationary: the streak began no later than this window's start.
    final start = streakStart ?? windowStart;
    final elapsedMinutes = now.difference(start).inMinutes;
    if (elapsedMinutes >= thresholdMinutes) {
      return (streakStart: start, bedTime: start);
    }
    return (streakStart: start, bedTime: null);
  }

  void _stopAutoDetection() {
    _detectAccelSub?.cancel();
    _detectAccelSub = null;
    _autoDetectTimer?.cancel();
    _autoDetectTimer = null;
    _stationarySince = null;
    _detectWindowStart = DateTime.now();
  }

  // ── Accelerometer (active tracking) ──────────────────────────────────────

  void _startAccelerometer() {
    _accelerometerSub = accelerometerEventStream().listen((event) {
      final mag = sqrt(
        event.x * event.x + event.y * event.y + event.z * event.z,
      );
      // The first sample seeds the baseline; counting |9.8 - 0| as movement
      // would bias the first EMA sample and phase toward awake (#39).
      final delta = _lastMagnitude == null ? 0.0 : (mag - _lastMagnitude!).abs();
      _lastMagnitude = mag;

      _movementSum += delta;
      _movementSampleCount++;
      _currentMovement = _currentMovement * 0.9 + delta * 0.1;

      // Flush a bucket every 10 minutes of wall-clock time. Timing the bucket
      // (rather than counting samples) keeps the phase axis correct whatever
      // the sensor rate is (#38).
      final now = DateTime.now();
      if (now.difference(_bucketStart) >= _bucketDuration) {
        final avg = _movementSampleCount > 0
            ? _movementSum / _movementSampleCount
            : 0.0;
        _movementData.add(avg);
        _addPhase(avg, emit: true);
        _movementSum = 0;
        _movementSampleCount = 0;
        _bucketStart = now;
      }
    });
  }

  void _addPhase(double movement, {bool emit = false}) {
    final SleepPhase phase;
    if (movement > _awakeThreshold) {
      phase = SleepPhase.awake;
    } else if (movement > _lightSleepThreshold) {
      phase = SleepPhase.light;
    } else if (movement > _remSleepThreshold) {
      phase = SleepPhase.rem;
    } else {
      phase = SleepPhase.deep;
    }
    _sleepPhases.add(phase);

    if (emit) {
      _emitState(
        SleepTrackingState(
          isTracking: true,
          isAutoTracking: _isAutoTracking,
          bedTime: _bedTime,
          currentPhase: phase,
          currentMovement: _currentMovement,
        ),
      );
    }
  }

  // ── Record builder ────────────────────────────────────────────────────────

  SleepRecord _buildRecord(DateTime wakeTime) {
    int deepMin = 0, lightMin = 0, remMin = 0, awakeMin = 0;
    for (final phase in _sleepPhases) {
      switch (phase) {
        case SleepPhase.deep:
          deepMin += 10;
          break;
        case SleepPhase.light:
          lightMin += 10;
          break;
        case SleepPhase.rem:
          remMin += 10;
          break;
        case SleepPhase.awake:
          awakeMin += 10;
          break;
      }
    }

    final totalMin = wakeTime.difference(_bedTime!).inMinutes;
    final elapsed = totalMin > 0 ? totalMin : 0;

    // Each recorded phase bucket counts as 10 minutes even when tracking was
    // shorter than that (or stopped early), so the phase totals can overshoot
    // the real time in bed (#40). Allocate against the elapsed budget so the
    // phases never add up to more than the session.
    var remaining = elapsed;
    int take(int minutes) {
      final m = minutes < remaining ? minutes : remaining;
      remaining -= m;
      return m;
    }

    deepMin = take(deepMin);
    lightMin = take(lightMin);
    remMin = take(remMin);
    awakeMin = take(awakeMin);

    final efficiency = elapsed > 0
        ? (((elapsed - awakeMin) / elapsed) * 100).clamp(0, 100).round()
        : 0;
    final deepRatio = elapsed > 0 ? (deepMin / elapsed * 100) : 0.0;
    final quality =
        (((efficiency + deepRatio) / 2).round()).clamp(0, 100);

    return SleepRecord.create(
      bedTime: _bedTime!,
      wakeTime: wakeTime,
      sleepQuality: quality,
      deepSleepMinutes: deepMin,
      lightSleepMinutes: lightMin,
      remSleepMinutes: remMin,
      awakeMinutes: awakeMin,
      movementData: List<double>.from(_movementData),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  void _emitState(SleepTrackingState state) {
    if (!_stateController.isClosed) _stateController.add(state);
  }
}

/// Immutable snapshot of the current sleep-tracking state.
class SleepTrackingState {
  final bool isTracking;
  final bool isAutoTracking;
  final DateTime? bedTime;
  final SleepPhase currentPhase;
  final double currentMovement;

  const SleepTrackingState({
    required this.isTracking,
    this.isAutoTracking = false,
    this.bedTime,
    this.currentPhase = SleepPhase.awake,
    this.currentMovement = 0,
  });
}
