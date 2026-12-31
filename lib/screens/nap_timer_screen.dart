import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:isar/isar.dart';
import '../models/alarm.dart';
import '../models/alarm_stats.dart';
import '../services/alarm_service.dart';

import '../theme/app_theme.dart';
import '../widgets/rise_ui.dart';
/// Nap Timer Screen - PREMIUM FEATURE (FREE!)
class NapTimerScreen extends StatefulWidget {
  final Isar isar;
  
  const NapTimerScreen({super.key, required this.isar});

  @override
  State<NapTimerScreen> createState() => _NapTimerScreenState();
}

class _NapTimerScreenState extends State<NapTimerScreen> {
  int _selectedMinutes = 20;
  String _selectedPreset = 'Power Nap';
  Alarm? _activeNap;
  bool _isNapActive = false;
  DateTime? _napEndTime;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _loadActiveNap();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  /// Drive the active-nap countdown from the stored alarm time (#53).
  void _startCountdown(Alarm nap) {
    _countdownTimer?.cancel();
    _isNapActive = true;
    _napEndTime = nap.time;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final remaining = _remaining;
      if (remaining <= Duration.zero) {
        _countdownTimer?.cancel();
        _countdownTimer = null;
      }
      setState(() {});
    });
  }

  void _stopCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _isNapActive = false;
    _napEndTime = null;
  }

  Duration get _remaining {
    final end = _napEndTime;
    if (!_isNapActive || end == null) return Duration.zero;
    final left = end.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  String get _remainingString {
    final remaining = _remaining;
    final minutes = remaining.inMinutes;
    final seconds = remaining.inSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')} left';
  }

  Future<void> _loadActiveNap() async {
    try {
      final naps = await widget.isar.alarms
          .filter()
          .isNapAlarmEqualTo(true)
          .isEnabledEqualTo(true)
          .findAll();
      if (!mounted) return;
      if (naps.isEmpty) {
        _stopCountdown();
        setState(() => _activeNap = null);
      } else {
        _startCountdown(naps.first);
        setState(() => _activeNap = naps.first);
      }
    } catch (_) {
      // The screen still works for starting a nap; only the cancel card is
      // unavailable if the lookup fails.
    }
  }

  Future<void> _cancelNap(Alarm nap) async {
    final confirmed = await showRiseConfirm(
      context: context,
      title: 'Cancel this nap?',
      message: 'The nap alarm will be turned off.',
      cancelLabel: 'Keep nap',
      confirmLabel: 'Cancel nap',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await AlarmService.deleteAlarm(nap);
      if (!mounted) return;
      _stopCountdown();
      setState(() => _activeNap = null);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nap cancelled'),
          backgroundColor: AppColors.surfaceHigh,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      _showNapError('Could not cancel this nap: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('Nap Timer'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // Timer display
            _buildTimerDisplay(),
            if (_activeNap != null) ...[
              const SizedBox(height: 16),
              _buildActiveNapCard(_activeNap!),
            ],
            const SizedBox(height: 32),
            
            // Preset buttons
            _buildPresets(),
            const SizedBox(height: 24),
            
            // Custom time slider
            _buildCustomSlider(),
            const SizedBox(height: 32),
            
            // Mission selector
            _buildMissionSelector(),
            const SizedBox(height: 32),
            
            // Start button
            _buildStartButton(),
            const SizedBox(height: 24),
            
            // Nap tips
            _buildNapTips(),
          ],
        ),
      ),
    );
  }

  Widget _buildTimerDisplay() {
    final hours = _selectedMinutes ~/ 60;
    final minutes = _selectedMinutes % 60;
    
    return Container(
      width: 220,
      height: 220,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            AppColors.surfaceHigh.withValues(alpha: 0.3),
            Colors.transparent,
          ],
        ),
        border: Border.all(
          color: AppColors.surfaceHigh.withValues(alpha: 0.5),
          width: 3,
        ),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              '😴',
              style: TextStyle(fontSize: 40),
            ),
            const SizedBox(height: 8),
            Text(
              hours > 0 ? '${hours}h ${minutes}m' : '${minutes}m',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 42,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              _selectedPreset,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6),
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    ).animate().scale(begin: const Offset(0.8, 0.8), curve: Curves.elasticOut);
  }

  Widget _buildActiveNapCard(Alarm nap) {
    final h = nap.time.hour.toString().padLeft(2, '0');
    final m = nap.time.minute.toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
      ),
      child: Column(
        children: [
          Text(
            'Nap active · ends $h:$m',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _remainingString,
            style: TextStyle(
              color: AppColors.primary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _cancelNap(nap),
              icon: const Icon(Icons.cancel_outlined, size: 20),
              label: const Text('Cancel active nap'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                side: BorderSide(color: AppColors.error.withValues(alpha: 0.6)),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPresets() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Quick Presets',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: NapPresets.presets.entries.map((preset) {
            final isSelected = _selectedPreset == preset.key;
            return GestureDetector(
              onTap: () {
                setState(() {
                  _selectedPreset = preset.key;
                  _selectedMinutes = preset.value;
                });
              },
              child: AnimatedContainer(
                duration: AppMotion.adapt(context, AppMotion.small),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: isSelected 
                      ? AppColors.surfaceHigh
                      : AppColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected 
                        ? AppColors.surfaceHigh
                        : Colors.white.withValues(alpha: 0.1),
                  ),
                ),
                child: Column(
                  children: [
                    Text(
                      preset.key,
                      style: TextStyle(
                        color: isSelected ? Colors.white : Colors.white.withValues(alpha: 0.8),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${preset.value}m',
                      style: TextStyle(
                        color: isSelected 
                            ? Colors.white.withValues(alpha: 0.8)
                            : AppColors.primary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildCustomSlider() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Custom Duration',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              '${_selectedMinutes}m',
              style: const TextStyle(
                color: AppColors.primary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: AppColors.surfaceHigh,
            inactiveTrackColor: Colors.white.withValues(alpha: 0.1),
            thumbColor: AppColors.primary,
            overlayColor: AppColors.primary.withValues(alpha: 0.2),
          ),
          child: Slider(
            value: _selectedMinutes.toDouble(),
            min: 5,
            max: 180,
            divisions: 35,
            onChanged: (value) {
              setState(() {
                _selectedMinutes = value.round();
                _selectedPreset = 'Custom';
              });
            },
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('5m', style: TextStyle(color: Colors.white.withValues(alpha: 0.5))),
            Text('3h', style: TextStyle(color: Colors.white.withValues(alpha: 0.5))),
          ],
        ),
      ],
    );
  }

  MissionType _selectedMission = MissionType.shake;

  Widget _buildMissionSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Wake-Up Mission',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              MissionType.shake,
              MissionType.math,
              MissionType.memory,
              MissionType.walking,
            ].map((mission) {
              final isSelected = _selectedMission == mission;
              return GestureDetector(
                onTap: () => setState(() => _selectedMission = mission),
                child: Container(
                  margin: const EdgeInsets.only(right: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: isSelected 
                        ? AppColors.primary.withValues(alpha: 0.2)
                        : AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isSelected 
                          ? AppColors.primary
                          : Colors.transparent,
                    ),
                  ),
                  child: Row(
                    children: [
                      Text(mission.icon, style: const TextStyle(fontSize: 20)),
                      const SizedBox(width: 8),
                      Text(
                        mission.displayName,
                        style: TextStyle(
                          color: isSelected ? AppColors.primary : Colors.white,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildStartButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: _startNap,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.surfaceHigh,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.bedtime, size: 24),
            const SizedBox(width: 12),
            Text(
              'Start $_selectedMinutes min Nap',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    ).animate().fadeIn(delay: 300.ms).slideY(begin: 0.2);
  }

  Widget _buildNapTips() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.lightbulb, color: Color(0xFFFFD700), size: 20),
              SizedBox(width: 8),
              Text(
                'Nap Tips',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            NapPresets.getDescription(_selectedPreset),
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.7),
              fontSize: 13,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '• Nap in a dark, quiet space\n• Avoid napping after 3 PM\n• Set a consistent nap time',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.5),
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _startNap() async {
    final napAlarm = Alarm.createNap(
      durationMinutes: _selectedMinutes,
      missionType: _selectedMission,
    );

    try {
      await widget.isar.writeTxn(() async {
        await widget.isar.alarms.put(napAlarm);
      });

      // scheduleAlarm returns false (and disables the row) when the OS refuses
      // to arm it, and can throw on a DB failure. Either way we must not claim
      // a nap that was never set (#193).
      final scheduled = await AlarmService.scheduleAlarm(napAlarm);

      if (!mounted) return;
      if (!scheduled) {
        await _deletePhantomNap(napAlarm.id);
        if (!mounted) return;
        _showNapError('Could not start this nap. Check permissions and try again.');
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Nap alarm set for $_selectedMinutes minutes'),
          backgroundColor: AppColors.surfaceHigh,
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      // Best-effort cleanup of the row written before the failure.
      await _deletePhantomNap(napAlarm.id);
      if (!mounted) return;
      _showNapError('Could not start nap: $e');
    }
  }

  /// Remove a nap alarm row that was persisted but never armed, so the alarms
  /// list does not show a nap that never rang (#193).
  Future<void> _deletePhantomNap(int alarmId) async {
    try {
      await widget.isar.writeTxn(() async {
        await widget.isar.alarms.delete(alarmId);
      });
    } catch (_) {
      // Best-effort; the user already sees the error.
    }
  }

  void _showNapError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.error,
      ),
    );
  }
}
