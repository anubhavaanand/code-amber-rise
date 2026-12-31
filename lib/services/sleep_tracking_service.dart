import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:isar/isar.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/sleep_record.dart';
import 'log.dart';
import 'sleep_phase_detector.dart';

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

  // Sleep-phase thresholds live on [SleepPhase] (single source of truth, #62).

  // ── Active-tracking state ─────────────────────────────────────────────────
  bool _isTracking = false;
  bool _isAutoTracking = false;
  DateTime? _bedTime;

  StreamSubscription? _accelerometerSub;
  Timer? _autoDetectTimer;

  /// SharedPreferences key holding the active-session checkpoint (#219).
  static const String _checkpointKey = 'active_sleep_session';

  /// Periodically flushes the active-session checkpoint while tracking (#219).
  Timer? _checkpointTimer;

  // Phase detection (#43). The accelerometer listener buffers the latest
  // magnitude; a 10-second cadence feeds it to the detector's algorithm, whose
  // output is what gets recorded.
  final SleepPhaseDetector _phaseDetector = SleepPhaseDetector();
  Timer? _phaseTimer;
  double? _latestMagnitude;
  bool _hasFreshMagnitude = false;
  SleepPhase _detectedPhase = SleepPhase.unknown;

  /// Watches the bedtime window so auto-detection starts at bedtime even
  /// while the app stays in the foreground (#220).
  Timer? _windowTimer;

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
  // Epoch ms of each bucket's start, parallel to [_movementData] (#154).
  final List<int> _movementTimestamps = [];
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
  late final StreamController<SleepTrackingState> _stateController =
      StreamController<SleepTrackingState>.broadcast(onListen: _replayState);

  /// The most recent state, replayed to new subscribers (#150).
  SleepTrackingState _currentState = const SleepTrackingState(isTracking: false);

  /// Stream of [SleepTrackingState] updates, suitable for StreamBuilder widgets.
  ///
  /// A new listener immediately receives the current state, so it never sits
  /// on an empty state until the next change (#150).
  Stream<SleepTrackingState> get stateStream => _stateController.stream;

  void _replayState() {
    // Defer so the event cannot be delivered before listen() returns.
    scheduleMicrotask(() {
      if (!_stateController.isClosed) {
        _stateController.add(_currentState);
      }
    });
  }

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
    await _instance!._restoreSessionCheckpoint();
    return _instance!;
  }


  /// The configured bedtime, falling back to the 22:00 default before the
  /// service is initialised (e.g. in isolated widget tests).
  static TimeOfDay get configuredBedtime =>
      _instance?._bedtime ?? const TimeOfDay(hour: 22, minute: 0);

  /// Disposes the singleton if one has been initialised (#148).
  static void disposeInstance() {
    _instance?.dispose();
  }

  /// Release resources and clear the singleton (#148).
  ///
  /// Cancels the sensor subscriptions and timers, closes the state stream and
  /// resets the instance so a later [initialize] starts cleanly.
  void dispose() {
    // Keep the checkpoint of an active session so it is restored at the next
    // [initialize] if the process is killed (#219); only [stopTracking] ends a
    // session. Flush once more so the last minute of progress is included.
    if (_isTracking) unawaited(persistSessionCheckpoint());
    _checkpointTimer?.cancel();
    _checkpointTimer = null;
    _accelerometerSub?.cancel();
    _accelerometerSub = null;
    _phaseTimer?.cancel();
    _phaseTimer = null;
    _detectAccelSub?.cancel();
    _detectAccelSub = null;
    _autoDetectTimer?.cancel();
    _autoDetectTimer = null;
    _windowTimer?.cancel();
    _windowTimer = null;
    _isTracking = false;
    if (!_stateController.isClosed) _stateController.close();
    if (identical(_instance, this)) _instance = null;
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

  /// Re-read persisted settings into memory and re-sync auto-detection.
  ///
  /// For settings written straight to SharedPreferences (such as a persona
  /// preset's defaults) rather than through [saveSettings].
  Future<void> reloadSettings() async {
    await _loadSettings();
    _syncAutoDetection();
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
      // Enable/disable auto-detection as soon as the setting changes (#220).
      _syncAutoDetection();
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
    _movementTimestamps.clear();
    _sleepPhases.clear();
    _movementSum = 0;
    _movementSampleCount = 0;
    _currentMovement = 0;
    _lastMagnitude = null;
    _bucketStart = DateTime.now();
    _phaseDetector.reset();
    _latestMagnitude = null;
    _hasFreshMagnitude = false;
    _detectedPhase = SleepPhase.unknown;

    _startAccelerometer();
    _phaseTimer = Timer.periodic(
      Duration(milliseconds: SleepPhaseDetector.pointIntervalMs),
      (_) => _feedPhaseSample(),
    );
    _startCheckpointTimer();
    unawaited(persistSessionCheckpoint());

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
    _phaseTimer?.cancel();
    _phaseTimer = null;
    _checkpointTimer?.cancel();
    _checkpointTimer = null;
    await _clearSessionCheckpoint();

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
      _movementTimestamps.add(_bucketStart.millisecondsSinceEpoch);
      _addPhase(
        _detectedPhase != SleepPhase.unknown
            ? _detectedPhase
            : SleepPhase.fromMovement(avg),
      );
    }

    final record = _buildRecord(wakeTime);

    await _isar.writeTxn(() async {
      await _isar.sleepRecords.put(record);
    });

    _emitState(const SleepTrackingState(isTracking: false));
    return record;
  }

  // ── Session checkpoint (#219) ─────────────────────────────────────────────

  void _startCheckpointTimer() {
    _checkpointTimer?.cancel();
    _checkpointTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_isTracking) unawaited(persistSessionCheckpoint());
    });
  }

  /// Writes the active session state to SharedPreferences so an OS kill does
  /// not lose the night (#219). No-op when not tracking.
  @visibleForTesting
  Future<void> persistSessionCheckpoint() async {
    if (!_isTracking || _bedTime == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _checkpointKey,
      jsonEncode({
        'v': 1,
        'auto': _isAutoTracking,
        'bedTime': _bedTime!.millisecondsSinceEpoch,
        'bucketStart': _bucketStart.millisecondsSinceEpoch,
        'movementData': _movementData,
        'movementTimestamps': _movementTimestamps,
        'sleepPhases': _sleepPhases.map((p) => p.name).toList(),
        'movementSum': _movementSum,
        'movementSampleCount': _movementSampleCount,
        'currentMovement': _currentMovement,
        'lastMagnitude': _lastMagnitude,
        'detectedPhase': _detectedPhase.name,
      }),
    );
  }

  Future<void> _clearSessionCheckpoint() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_checkpointKey);
  }

  /// Restores a checkpoint written before an OS kill, if one exists (#219).
  /// A malformed checkpoint is logged and discarded rather than crashing
  /// startup.
  Future<void> _restoreSessionCheckpoint() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_checkpointKey);
    if (raw == null) return;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      if (map['v'] != 1) throw const FormatException('unsupported version');
      final bedTime = DateTime.fromMillisecondsSinceEpoch(map['bedTime'] as int);
      final bucketStart =
          DateTime.fromMillisecondsSinceEpoch(map['bucketStart'] as int);
      final movementData =
          (map['movementData'] as List).cast<num>().map((n) => n.toDouble()).toList();
      final movementTimestamps =
          (map['movementTimestamps'] as List).cast<int>().toList();
      if (movementData.length != movementTimestamps.length) {
        throw const FormatException('movement arrays are out of sync');
      }
      SleepPhase parsePhase(Object? name) {
        for (final p in SleepPhase.values) {
          if (p.name == name) return p;
        }
        return SleepPhase.unknown;
      }

      final phases =
          (map['sleepPhases'] as List).map(parsePhase).toList();
      final lastMagnitude = map['lastMagnitude'];

      _isAutoTracking = map['auto'] as bool;
      _bedTime = bedTime;
      _bucketStart = bucketStart;
      _movementData
        ..clear()
        ..addAll(movementData);
      _movementTimestamps
        ..clear()
        ..addAll(movementTimestamps);
      _sleepPhases
        ..clear()
        ..addAll(phases.where((p) => p != SleepPhase.unknown));
      _movementSum = (map['movementSum'] as num).toDouble();
      _movementSampleCount = map['movementSampleCount'] as int;
      _currentMovement = (map['currentMovement'] as num).toDouble();
      _lastMagnitude =
          lastMagnitude == null ? null : (lastMagnitude as num).toDouble();
      _detectedPhase = parsePhase(map['detectedPhase']);
      _phaseDetector.reset();
      _latestMagnitude = null;
      _hasFreshMagnitude = false;
      _isTracking = true;
    } catch (e) {
      logError('Discarding malformed sleep session checkpoint: $e');
      await _clearSessionCheckpoint();
      return;
    }

    _startAccelerometer();
    _phaseTimer = Timer.periodic(
      Duration(milliseconds: SleepPhaseDetector.pointIntervalMs),
      (_) => _feedPhaseSample(),
    );
    _startCheckpointTimer();
    _emitState(
      SleepTrackingState(
        isTracking: true,
        isAutoTracking: _isAutoTracking,
        bedTime: _bedTime,
        currentPhase: _detectedPhase == SleepPhase.unknown
            ? SleepPhase.awake
            : _detectedPhase,
        currentMovement: _currentMovement,
      ),
    );
  }

  // ── App-lifecycle hooks ───────────────────────────────────────────────────

  /// Call when the app enters the background.
  ///
  /// If auto-sleep-tracking is enabled and the current time falls within
  /// the configured bedtime window, begin monitoring for sleep onset.
  void onAppBackground() {
    _syncAutoDetection();
  }

  /// Call when the app returns to the foreground.
  ///
  /// Re-checks the bedtime window (#220): if the window opened while the app
  /// was backgrounded, detection starts now instead of silently never running.
  void onAppForeground() {
    _stopAutoDetection();
    _syncAutoDetection();
  }

  /// Starts or stops auto-detection so it runs exactly when auto-tracking is
  /// enabled, the bedtime window is open, and no manual session is active.
  ///
  /// Driven by both lifecycle transitions and a periodic window timer (#220),
  /// because a foreground user at bedtime may lock the screen without the app
  /// observing a lifecycle transition, or the window may open while the app is
  /// already backgrounded.
  void _syncAutoDetection() {
    final shouldDetect =
        _autoSleepTrackingEnabled && !_isTracking && isInBedtimeWindow;
    if (shouldDetect) {
      if (_detectAccelSub == null) _startAutoDetection();
    } else if (_detectAccelSub != null) {
      _stopAutoDetection();
    }
    _syncWindowTimer();
  }

  void _syncWindowTimer() {
    if (!_autoSleepTrackingEnabled) {
      _windowTimer?.cancel();
      _windowTimer = null;
      return;
    }
    _windowTimer ??= Timer.periodic(const Duration(minutes: 1), (_) {
      if (_isTracking) return;
      _syncAutoDetection();
    });
  }

  /// Re-evaluates auto-detection on the current clock (#220). Called when the
  /// auto-tracking setting changes, on lifecycle transitions and exposed for
  /// tests.
  void refreshAutoDetection() => _syncAutoDetection();

  /// Pure bedtime-window test used by [isInBedtimeWindow] (#220): true within
  /// two hours either side of [bedtime], wrapping over midnight.
  @visibleForTesting
  static bool withinBedtimeWindow(TimeOfDay now, TimeOfDay bedtime) {
    final nowMin = now.hour * 60 + now.minute;
    final bedMin = bedtime.hour * 60 + bedtime.minute;
    final diff = ((nowMin - bedMin) % (24 * 60) + (24 * 60)) % (24 * 60);
    return diff <= 120 || diff >= (24 * 60) - 120;
  }

  // ── Bedtime window helper ─────────────────────────────────────────────────

  /// Returns true if the current time is within ±2 hours of the set bedtime.
  ///
  /// Uses modular arithmetic so the window wraps correctly around midnight.
  /// Example: bedtime = 23:00, window = [21:00, 01:00].
  bool get isInBedtimeWindow => withinBedtimeWindow(TimeOfDay.now(), _bedtime);

  // ── Auto-detection ────────────────────────────────────────────────────────

  void _startAutoDetection() {
    _detectMovementSum = 0;
    _detectSampleCount = 0;
    _stationarySince = null;
    _detectWindowStart = DateTime.now();
    double? lastMag;

    _detectAccelSub = _listenToAccelerometer((event) {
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

  /// Times which tracking bucket a sample at [now] belongs to (#154).
  ///
  /// Returns the bucket's start timestamp when a new bucket begins, or null
  /// while the current one is still open. Buckets are flushed on wall-clock
  /// boundaries rather than by a fixed sample count, so throttling or a dropped
  /// sensor event cannot shift every later point in time.
  static DateTime? bucketBoundary(DateTime now, DateTime bucketStart,
      {Duration bucket = _bucketDuration}) {
    return now.difference(bucketStart) >= bucket ? now : null;
  }

  /// Subscribes to the accelerometer without letting an unavailable sensor
  /// plugin escape as an unhandled async error.
  ///
  /// sensors_plus fires an unawaited `invokeMethod` (sampling period) when the
  /// stream is created, so a missing platform channel surfaces as a zone error
  /// rather than a stream error. Guarding the call keeps tracking functional
  /// (the listener simply never fires) on hosts without the sensor plugin.
  StreamSubscription<AccelerometerEvent>? _listenToAccelerometer(
    void Function(AccelerometerEvent event) onData,
  ) {
    StreamSubscription<AccelerometerEvent>? subscription;
    runZonedGuarded(() {
      subscription = accelerometerEventStream().listen(
        onData,
        onError: (Object _) {
          // No sensor on this platform (or the channel is unavailable): an
          // absent stream is not a crash. The listener simply never fires.
        },
      );
    }, (Object _, StackTrace __) {
      // MissingPluginException from the unawaited sampling-period call.
    });
    return subscription;
  }

  void _startAccelerometer() {
    _accelerometerSub = _listenToAccelerometer((event) {
      final mag = sqrt(
        event.x * event.x + event.y * event.y + event.z * event.z,
      );
      _latestMagnitude = mag;
      _hasFreshMagnitude = true;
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
      final boundary = bucketBoundary(now, _bucketStart);
      if (boundary != null) {
        final avg = _movementSampleCount > 0
            ? _movementSum / _movementSampleCount
            : 0.0;
        _movementData.add(avg);
        // The bucket is anchored at its start, not at the moment it flushed.
        _movementTimestamps.add(_bucketStart.millisecondsSinceEpoch);
        _addPhase(
          _detectedPhase != SleepPhase.unknown
              ? _detectedPhase
              : SleepPhase.fromMovement(avg),
          emit: true,
        );
        _movementSum = 0;
        _movementSampleCount = 0;
        _bucketStart = boundary;
        unawaited(persistSessionCheckpoint());
      }
    });
  }

  /// Feeds the latest accelerometer magnitude to the detector on the 10-second
  /// point cadence, or a missing-sample marker when no reading arrived (#43).
  void _feedPhaseSample() {
    final magnitude = _hasFreshMagnitude ? (_latestMagnitude ?? -1.0) : -1.0;
    _hasFreshMagnitude = false;
    _detectedPhase = _phaseDetector.addSample(magnitude);
  }

  void _addPhase(SleepPhase phase, {bool emit = false}) {
    // Actigraphy cannot identify REM (#153): only phases the detector can
    // actually observe are recorded.
    if (phase == SleepPhase.unknown) return;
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
    int deepMin = 0, lightMin = 0, awakeMin = 0;
    for (final phase in _sleepPhases) {
      switch (phase) {
        case SleepPhase.deep:
          deepMin += 10;
          break;
        case SleepPhase.light:
          lightMin += 10;
          break;
        case SleepPhase.awake:
          awakeMin += 10;
          break;
        case SleepPhase.unknown:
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
      // REM is not measured by actigraphy (#153); the field stays for schema
      // compatibility and is reported as 0.
      remSleepMinutes: 0,
      awakeMinutes: awakeMin,
      movementData: List<double>.from(_movementData),
      movementTimestamps: List<int>.from(_movementTimestamps),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  void _emitState(SleepTrackingState state) {
    _currentState = state;
    if (!_stateController.isClosed) _stateController.add(state);
  }

  /// The current state snapshot, also replayed to new [stateStream] listeners.
  SleepTrackingState get state => _currentState;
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
