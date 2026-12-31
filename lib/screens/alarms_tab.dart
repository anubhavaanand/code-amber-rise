import 'package:flutter/cupertino.dart';
import 'package:isar/isar.dart';

import '../models/alarm.dart';
import '../models/sleep_record.dart';
import '../services/alarm_service.dart';
import '../services/log.dart';
import '../services/sleep_tracking_service.dart';
import '../theme/app_theme.dart';
import '../widgets/next_alarm_card.dart';
import '../widgets/rise_button.dart';
import '../widgets/rise_ui.dart';
import 'alarm_edit_screen.dart';
import 'night_clock_screen.dart';

/// The Alarms tab.
///
/// Answers "what will wake me, and when?" — and, because the sleep data lives
/// here too, "how did last night go?" The layout is a grouped card feed:
/// each card is a self-contained summary that either expands or navigates.
class AlarmsTab extends StatefulWidget {
  const AlarmsTab({super.key, required this.isar});

  final Isar isar;

  @override
  State<AlarmsTab> createState() => _AlarmsTabState();
}

class _AlarmsTabState extends State<AlarmsTab> {
  List<Alarm> _alarms = [];
  SleepRecord? _lastNight;
  bool _loading = true;
  bool _loadError = false;
  bool _tracking = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final alarms = await widget.isar.alarms.where().sortByTime().findAll();
      final lastNight = await widget.isar.sleepRecords
          .where()
          .sortByBedTimeDesc()
          .findFirst();

      if (!mounted) return;
      setState(() {
        _alarms = alarms;
        _lastNight = lastNight;
        _tracking = SleepTrackingService.instance.isTracking;
        _loadError = false;
        _loading = false;
      });
    } catch (e, st) {
      // An Isar error or a locked database must not leave the tab spinning
      // forever (#185): show a retry state instead.
      logError('❌ Error loading alarms tab: $e\n$st');
      if (!mounted) return;
      setState(() {
        _loadError = true;
        _loading = false;
      });
    }
  }

  Alarm? get _nextAlarm {
    Alarm? best;
    var bestTrigger = DateTime.now();
    var found = false;

    for (final alarm in _alarms) {
      if (!alarm.isEnabled) continue;
      final trigger = alarm.repeatDays.isEmpty
          ? alarm.time
          : AlarmService.calculateNextAlarmTime(alarm);
      if (trigger.isBefore(DateTime.now())) continue;
      if (!found || trigger.isBefore(bestTrigger)) {
        best = alarm;
        bestTrigger = trigger;
        found = true;
      }
    }
    return best;
  }

  Future<void> _toggle(Alarm alarm) async {
    riseHaptic();
    // Capture intent before toggling: on failure the service leaves isEnabled
    // unchanged, so reading it afterwards would describe the wrong action.
    final turningOn = !alarm.isEnabled;
    final ok = await AlarmService.toggleAlarm(alarm);
    await _load();
    if (!ok && mounted) {
      showRiseToast(
        context,
        turningOn
            ? 'Could not turn this alarm on'
            : 'Could not turn this alarm off',
        icon: CupertinoIcons.exclamationmark_triangle_fill,
        color: AppColors.error,
      );
    }
  }

  Future<void> _edit(Alarm? alarm) async {
    final target = alarm ??
        Alarm.create(time: DateTime.now().add(const Duration(hours: 8)));
    await Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => AlarmEditScreen(
          isar: widget.isar,
          alarm: target,
          isNew: alarm == null,
        ),
      ),
    );
    await _load();
  }

  // Open the night clock rather than pushing the root route (#114): pushing '/'
  // stacked another HomeShell on top of the current one.
  Future<void> _openTracking() async {
    await Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => const NightClockScreen(),
        fullscreenDialog: true,
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const RiseLoading();

    if (_loadError) {
      return RiseEmptyState(
        icon: CupertinoIcons.exclamationmark_triangle_fill,
        title: 'Could not load your alarms',
        subtitle: 'Something went wrong while reading your data. '
            'Pull down or tap Retry to try again.',
        action: RiseButton.primary(
          label: 'Retry',
          icon: CupertinoIcons.arrow_clockwise,
          onPressed: () {
            setState(() {
              _loadError = false;
              _loading = true;
            });
            _load();
          },
        ),
      );
    }

    final next = _nextAlarm;

    return RiseRefreshView(
      onRefresh: _load,
      children: [
        if (next != null)
          NextAlarmCard(
            alarm: next,
            onToggle: () => _toggle(next),
            onEdit: () => _edit(next),
          )
        else
          _EmptyNextAlarm(onTap: () => _edit(null)),
        const RiseSectionHeader('Last night'),
        _LastNightCard(record: _lastNight),
        const RiseSectionHeader('Tonight'),
        _TonightCard(
          tracking: _tracking,
          bedtimeHour: _bedtimeHour,
          bedtimeMinute: _bedtimeMinute,
          onOpen: _openTracking,
        ),
        const RiseSectionHeader('Alarms'),
        if (_alarms.isEmpty)
          _NoAlarms(onTap: () => _edit(null))
        else
          RiseGroupedList(
            children: [
              for (final alarm in _alarms)
                _AlarmRow(
                  alarm: alarm,
                  onToggle: () => _toggle(alarm),
                  onEdit: () => _edit(alarm),
                ),
            ],
          ),
      ],
    );
  }

  // The Tonight card is a suggestion based on the user's configured bedtime,
  // not the actual time they went to bed on the last recorded night (#115).
  int get _bedtimeHour => SleepTrackingService.configuredBedtime.hour;

  int get _bedtimeMinute => SleepTrackingService.configuredBedtime.minute;
}

class _LastNightCard extends StatelessWidget {
  const _LastNightCard({required this.record});

  final SleepRecord? record;

  @override
  Widget build(BuildContext context) {
    if (record == null) {
      return RiseCard(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            const Icon(
              CupertinoIcons.moon_stars,
              color: AppColors.onSurfaceVariant,
              size: 22,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('No sleep recorded yet', style: AppType.body),
                  const SizedBox(height: 3),
                  Text(
                    'Start tracking tonight to see it here.',
                    style: AppType.footnote
                        .copyWith(color: AppColors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final total = record!.totalSleepMinutes;
    final h = total ~/ 60;
    final m = total % 60;

    return RiseCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('$h', style: AppType.title1),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('h', style: AppType.headline),
              ),
              const SizedBox(width: 2),
              Text('$m', style: AppType.title1),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('m', style: AppType.headline),
              ),
              const Spacer(),
              _QualityBadge(score: record!.sleepQuality),
            ],
          ),
          const SizedBox(height: 16),
          _PhaseBar(record: record!),
          const SizedBox(height: 12),
          const Row(
            children: [
              _Legend(color: AppColors.phaseDeep, label: 'Deep'),
              SizedBox(width: 14),
              _Legend(color: AppColors.phaseLight, label: 'Light'),
              SizedBox(width: 14),
              _Legend(color: AppColors.phaseRem, label: 'REM'),
              SizedBox(width: 14),
              _Legend(color: AppColors.phaseAwake, label: 'Awake'),
            ],
          ),
        ],
      ),
    );
  }
}

class _QualityBadge extends StatelessWidget {
  const _QualityBadge({required this.score});

  final int score;

  @override
  Widget build(BuildContext context) {
    final color = score >= 80
        ? AppColors.primary
        : score >= 50
            ? AppColors.teal
            : AppColors.error;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        '$score',
        style: AppType.footnoteSemibold.copyWith(color: color),
      ),
    );
  }
}

class _PhaseBar extends StatelessWidget {
  const _PhaseBar({required this.record});

  final SleepRecord record;

  @override
  Widget build(BuildContext context) {
    final deep = record.deepSleepMinutes;
    final light = record.lightSleepMinutes;
    final rem = record.remSleepMinutes;
    final awake = record.awakeMinutes;
    final total = (deep + light + rem + awake).toDouble();

    if (total <= 0) {
      return Container(
        height: 10,
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(5),
        ),
      );
    }

    // Zero-duration phases are skipped rather than rendered as a minimum-width
    // sliver, which misrepresented the night (#66).
    final segments = <Widget>[];
    void addSegment(int minutes, Color color) {
      if (minutes > 0) segments.add(_seg(minutes / total, color));
    }

    addSegment(deep, AppColors.phaseDeep);
    addSegment(light, AppColors.phaseLight);
    addSegment(rem, AppColors.phaseRem);
    addSegment(awake, AppColors.phaseAwake);

    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: SizedBox(
        height: 10,
        child: Row(children: segments),
      ),
    );
  }

  Widget _seg(double fraction, Color color) => Expanded(
        flex: (fraction * 1000).round().clamp(1, 1000),
        child: ColoredBox(color: color),
      );
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: AppType.caption2.copyWith(color: AppColors.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _TonightCard extends StatelessWidget {
  const _TonightCard({
    required this.tracking,
    required this.bedtimeHour,
    required this.bedtimeMinute,
    required this.onOpen,
  });

  final bool tracking;
  final int bedtimeHour;
  final int bedtimeMinute;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final hh = bedtimeHour.toString().padLeft(2, '0');
    final mm = bedtimeMinute.toString().padLeft(2, '0');

    return RiseGroupedList(
      children: [
        RiseRow(
          icon: tracking ? CupertinoIcons.moon_stars : CupertinoIcons.moon,
          iconColor: tracking ? AppColors.teal : AppColors.onSurfaceVariant,
          title: tracking ? 'Tracking tonight' : 'Not tracking',
          subtitle: 'Suggested bedtime $hh:$mm',
          onTap: onOpen,
        ),
      ],
    );
  }
}

class _AlarmRow extends StatelessWidget {
  const _AlarmRow({
    required this.alarm,
    required this.onToggle,
    required this.onEdit,
  });

  final Alarm alarm;
  final VoidCallback onToggle;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          // Only the left content opens the editor; the switch sits outside
          // its tap target so a tap near it cannot do both (#187).
          Expanded(
            child: CupertinoButton(
              padding: const EdgeInsets.only(left: 16, right: 8),
              minimumSize: const Size(double.infinity, 60),
              pressedOpacity: 0.55,
              onPressed: onEdit,
              child: Row(
                children: [
                  Text(alarm.missionType.icon,
                      style: const TextStyle(fontSize: 19)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              alarm.timeString,
                              style: AppType.title3.copyWith(
                                color: alarm.isEnabled
                                    ? AppColors.onSurface
                                    : AppColors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                alarm.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.footnote.copyWith(
                                  color: AppColors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          alarm.repeatDaysString,
                          style: AppType.caption1.copyWith(
                            color: AppColors.onSurfaceFaint,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: RiseSwitch(value: alarm.isEnabled, onChanged: (_) => onToggle()),
          ),
        ],
      ),
    );
  }
}

class _EmptyNextAlarm extends StatelessWidget {
  const _EmptyNextAlarm({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return RiseCard(
      clip: true,
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        minimumSize: const Size(double.infinity, 92),
        pressedOpacity: 0.6,
        onPressed: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    CupertinoIcons.alarm,
                    color: AppColors.primary,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Text('No alarm set', style: AppType.headline),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Set one and Rise will make sure you are awake for it.',
                style: AppType.footnote
                    .copyWith(color: AppColors.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoAlarms extends StatelessWidget {
  const _NoAlarms({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Text(
          'No alarms yet',
          style: AppType.footnote.copyWith(color: AppColors.onSurfaceVariant),
        ),
      ),
    );
  }
}
