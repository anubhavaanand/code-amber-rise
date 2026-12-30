import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:isar/isar.dart';
import '../models/sleep_record.dart';
import '../services/sleep_tracking_service.dart';
import '../theme/app_theme.dart';
import '../widgets/rise_button.dart';
import '../widgets/rise_ui.dart';

class SleepTrackingScreen extends StatefulWidget {
  final Isar isar;

  /// Optional alarm time to display on the pre-tracking screen.
  final DateTime? alarmTime;

  /// When true the screen auto-starts tracking without waiting for the user
  /// to tap "Start Sleep Tracking".
  final bool autoStart;

  const SleepTrackingScreen({
    Key? key,
    required this.isar,
    this.alarmTime,
    this.autoStart = false,
  }) : super(key: key);

  @override
  State<SleepTrackingScreen> createState() => _SleepTrackingScreenState();
}

class _SleepTrackingScreenState extends State<SleepTrackingScreen>
    with TickerProviderStateMixin {
  // Delegate tracking to the shared service.
  late final SleepTrackingService _service = SleepTrackingService.instance;

  StreamSubscription<SleepTrackingState>? _stateSub;
  SleepTrackingState _state = const SleepTrackingState(isTracking: false);

  // UI refresh timer (elapsed time counter)
  Timer? _uiTimer;

  // Animation controller for breathing circle
  late AnimationController _breathController;
  late Animation<double> _breathAnimation;

  Duration get _elapsedTime =>
      _service.bedTime != null
          ? DateTime.now().difference(_service.bedTime!)
          : Duration.zero;

  @override
  void initState() {
    super.initState();

    _breathController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );
    _breathController.repeat(reverse: true);

    _breathAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _breathController, curve: Curves.easeInOut),
    );

    // Subscribe to service state
    _stateSub = _service.stateStream.listen((s) {
      if (mounted) setState(() => _state = s);
    });

    // Seed from current service state
    _state = SleepTrackingState(
      isTracking: _service.isTracking,
      isAutoTracking: _service.isAutoTracking,
      bedTime: _service.bedTime,
      currentMovement: _service.currentMovement,
    );

    if (_state.isTracking) {
      _startUiTimer();
    }

    // Auto-start if requested (e.g. launched from bedtime notification)
    if (widget.autoStart && !_service.isTracking) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _startTracking());
    }
  }

  @override
  void dispose() {
    _uiTimer?.cancel();
    _stateSub?.cancel();
    _breathController.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _startTracking() {
    _service.startTracking();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersive);
    _startUiTimer();
  }

  void _startUiTimer() {
    _uiTimer?.cancel();
    _uiTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _stopTracking() async {
    _uiTimer?.cancel();
    final record = await _service.stopTracking();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    if (mounted && record != null) {
      _showSleepSummary(record);
    }
  }

  void _showSleepSummary(SleepRecord record) {
    final qualityColor = Color(record.qualityColor);
    showRiseDraggableSheet<void>(
      context: context,
      initialSize: 0.78,
      minSize: 0.5,
      maxSize: 0.94,
      builder: (context, controller) => SingleChildScrollView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(
          children: [
            // Quality score circle
            Container(
              width: 156,
              height: 156,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    qualityColor.withValues(alpha: 0.3),
                    CupertinoColors.transparent,
                  ],
                ),
              ),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${record.sleepQuality}%',
                      style: AppType.largeTitle.copyWith(color: qualityColor),
                    ),
                    Text(
                      record.qualityRating,
                      style: AppType.subhead.copyWith(color: qualityColor),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 28),
            RiseGroupedList(
              separatorIndent: 54,
              children: [
                _buildSummaryRow(
                  icon: CupertinoIcons.bed_double,
                  label: 'Sleep Duration',
                  value: record.sleepDurationString,
                ),
                _buildSummaryRow(
                  icon: CupertinoIcons.moon_fill,
                  label: 'Deep Sleep',
                  value: '${record.deepSleepMinutes}m',
                  color: AppColors.phaseDeep,
                ),
                _buildSummaryRow(
                  icon: CupertinoIcons.waveform,
                  label: 'Light Sleep',
                  value: '${record.lightSleepMinutes}m',
                  color: AppColors.phaseLight,
                ),
                _buildSummaryRow(
                  icon: CupertinoIcons.eye,
                  label: 'REM Sleep',
                  value: '${record.remSleepMinutes}m',
                  color: AppColors.phaseRem,
                ),
                _buildSummaryRow(
                  icon: CupertinoIcons.clock,
                  label: 'Awake Time',
                  value: '${record.awakeMinutes}m',
                  color: AppColors.error,
                ),
              ],
            ),
            const SizedBox(height: 24),
            RiseButton.primary(
              label: 'Done',
              expand: true,
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryRow({
    required IconData icon,
    required String label,
    required String value,
    Color color = AppColors.primary,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              label,
              style: AppType.body.copyWith(color: AppColors.onSurfaceVariant),
            ),
          ),
          Text(
            value,
            style: AppType.headline.copyWith(color: color),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTracking = _state.isTracking;
    return CupertinoPageScaffold(
      backgroundColor: AppColors.background,
      navigationBar: isTracking ? null : const RiseNavBar(title: 'Sleep Tracking'),
      child: SafeArea(
        child: isTracking ? _buildTrackingView() : _buildStartView(),
      ),
    );
  }

  Widget _buildStartView() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const Spacer(),

          // Moon animation
          AnimatedBuilder(
            animation: _breathAnimation,
            builder: (context, child) => Transform.scale(
              scale: _breathAnimation.value,
              child: Container(
                width: 180,
                height: 180,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.surfaceHigh,
                      AppColors.surfaceHigh.withValues(alpha: 0.3),
                      CupertinoColors.transparent,
                    ],
                    stops: const [0.3, 0.6, 1.0],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.surfaceHigh.withValues(alpha: 0.4),
                      blurRadius: 60,
                      spreadRadius: 20,
                    ),
                  ],
                ),
                child: const Center(
                  child: Text('🌙', style: TextStyle(fontSize: 72)),
                ),
              ),
            ),
          )
              .animate()
              .fadeIn(duration: 1.seconds)
              .scale(begin: const Offset(0.8, 0.8)),

          const SizedBox(height: 40),

          Text('Sleep Tracking', style: AppType.title1),

          const SizedBox(height: 10),

          Text(
            'Place your phone on the mattress\nto track your sleep patterns',
            style: AppType.callout.copyWith(
              color: AppColors.onSurfaceVariant,
              height: 1.45,
            ),
            textAlign: TextAlign.center,
          ),

          if (widget.alarmTime != null) ...[
            const SizedBox(height: 20),
            RiseCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              radius: 20,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    CupertinoIcons.alarm,
                    color: AppColors.primary,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Alarm at ${_formatTime(widget.alarmTime!)}',
                    style: AppType.subhead.copyWith(color: AppColors.primary),
                  ),
                ],
              ),
            ),
          ],

          const Spacer(),

          _buildFeatureItem(CupertinoIcons.waveform, 'Sleep cycle analysis'),
          _buildFeatureItem(CupertinoIcons.chart_bar, 'Sleep quality score'),
          _buildFeatureItem(CupertinoIcons.clock, 'Sleep history tracking'),
          if (_service.autoSleepTrackingEnabled)
            _buildFeatureItem(
              CupertinoIcons.sparkles,
              'Auto-tracking active at bedtime',
            ),

          const SizedBox(height: 28),

          RiseButton.primary(
            label: 'Start Sleep Tracking',
            icon: CupertinoIcons.moon_fill,
            expand: true,
            onPressed: _startTracking,
          )
              .animate()
              .fadeIn(delay: 500.ms)
              .slideY(begin: 0.3, end: 0),

          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildFeatureItem(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, color: AppColors.teal, size: 19),
          const SizedBox(width: 12),
          Text(
            text,
            style: AppType.body.copyWith(color: AppColors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _buildTrackingView() {
    final phase = _state.currentPhase;
    final phaseColor = Color(phase.color);
    return GestureDetector(
      onTap: _showWakeUpDialog,
      child: Container(
        width: double.infinity,
        height: double.infinity,
        color: CupertinoColors.transparent,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_state.isAutoTracking)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppColors.surfaceHigh.withValues(alpha: 0.4),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        CupertinoIcons.sparkles,
                        color: AppColors.primary,
                        size: 15,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Auto-Tracking',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          color: AppColors.primary,
                          fontSize: AppSizes.footnote,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Current phase indicator
            AnimatedBuilder(
              animation: _breathAnimation,
              builder: (context, child) => Transform.scale(
                scale: _breathAnimation.value,
                child: Container(
                  width: 250,
                  height: 250,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        phaseColor,
                        phaseColor.withValues(alpha: 0.3),
                        CupertinoColors.transparent,
                      ],
                      stops: const [0.2, 0.5, 1.0],
                    ),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          _formatDuration(_elapsedTime),
                          style: AppType.largeTitle,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          phase.displayName,
                          style: AppType.headline.copyWith(color: phaseColor),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 56),

            // Movement indicator
            Column(
              children: [
                Text(
                  'Movement',
                  style: AppType.footnote.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: 200,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.onSurfaceGhost,
                    borderRadius: BorderRadius.circular(2),
                  ),
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: (_state.currentMovement / 3).clamp(0, 1),
                    child: Container(
                      decoration: BoxDecoration(
                        color: phaseColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 72),

            Text(
              'Tap anywhere to wake up',
              style: AppType.footnote.copyWith(
                color: AppColors.onSurfaceFaint,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showWakeUpDialog() async {
    final confirmed = await showRiseConfirm(
      context: context,
      title: 'Wake Up?',
      message: "You've been sleeping for ${_formatDuration(_elapsedTime)}",
      cancelLabel: 'Keep Sleeping',
      confirmLabel: 'Wake Up',
    );
    if (confirmed) {
      await _stopTracking();
    }
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes % 60;
    return '${hours}h ${minutes.toString().padLeft(2, '0')}m';
  }

  String _formatTime(DateTime time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }
}
