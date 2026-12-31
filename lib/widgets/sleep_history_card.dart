import 'package:flutter/material.dart';

import '../models/sleep_record.dart';
import '../theme/app_theme.dart';
import 'hypnogram.dart';
import 'phase_legend.dart';

/// One night in the history list.
///
/// The row always shows quality, times and duration. Tapping it expands the
/// night's hypnogram and phase breakdown, so a night can be inspected without
/// leaving the list - only the live night had that before.
class SleepHistoryCard extends StatelessWidget {
  const SleepHistoryCard({
    super.key,
    required this.record,
    required this.expanded,
    required this.onToggle,
    required this.onDelete,
  });

  final SleepRecord record;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onToggle,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              _Row(record: record, expanded: expanded),
              AnimatedCrossFade(
                duration: AppMotion.adapt(context, AppMotion.small),
                firstCurve: Curves.easeOutCubic,
                secondCurve: Curves.easeOutCubic,
                sizeCurve: Curves.easeOutCubic,
                crossFadeState: expanded
                    ? CrossFadeState.showFirst
                    : CrossFadeState.showSecond,
                firstChild: _Detail(
                  record: record,
                  theme: theme,
                  onDelete: onDelete,
                ),
                secondChild: const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.record, required this.expanded});

  final SleepRecord record;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qualityColor = _qualityColor(record.sleepQuality);

    return Row(
      children: [
        // Quality
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: qualityColor, width: 2),
          ),
          child: Center(
            child: Text(
              '${record.sleepQuality}%',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: qualityColor,
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),

        // Date and times
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _formatDate(record.bedTime),
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                '${_fmtTime(record.bedTime)} – ${_fmtTime(record.wakeTime)}',
                style: TextStyle(
                  fontSize: 14,
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),

        // Duration and rating
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              record.sleepDurationString,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              record.qualityRating,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(width: 4),
        AnimatedRotation(
          turns: expanded ? 0.5 : 0.0,
          duration: AppMotion.adapt(context, AppMotion.small),
          curve: Curves.easeOutCubic,
          child: Icon(
            Icons.expand_more,
            size: 18,
            color: AppColors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({
    required this.record,
    required this.theme,
    required this.onDelete,
  });

  final SleepRecord record;
  final ThemeData theme;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (record.movementData.isEmpty)
            _NoHypnogram()
          else ...[
            Hypnogram(
              movement: record.movementData,
              timestamps: record.movementTimestamps,
              height: 130,
            ),
            const SizedBox(height: 10),
            const PhaseLegend(),
            const SizedBox(height: 14),
          ],
          _PhaseRows(record: record),
          const Divider(height: 20),
          Row(
            children: [
              Icon(Icons.speed, size: 15, color: AppColors.onSurfaceVariant),
              const SizedBox(width: 8),
              Text(
                'Efficiency',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              Text(
                '${record.sleepEfficiency.toStringAsFixed(0)}%',
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Delete record'),
              style: TextButton.styleFrom(foregroundColor: AppColors.error),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown for records written before movement sampling, or naps that never
/// recorded it - the hypnogram needs per-interval samples to draw anything.
class _NoHypnogram extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppColors.radiusButton),
          border: Border.all(color: AppColors.outline),
        ),
        child: Text(
          'No movement data for this night',
          style: TextStyle(
            fontSize: 12,
            color: AppColors.onSurfaceFaint,
          ),
        ),
      ),
    );
  }
}

class _PhaseRows extends StatelessWidget {
  const _PhaseRows({required this.record});

  final SleepRecord record;

  @override
  Widget build(BuildContext context) {
    // Removed REM from the breakdown (#153): actigraphy cannot measure it.
    final rows = <(String, int, Color)>[
      ('Deep', record.deepSleepMinutes, AppColors.phaseDeep),
      ('Light', record.lightSleepMinutes, AppColors.phaseLight),
      ('Awake', record.awakeMinutes, AppColors.phaseAwake),
    ];

    final total = record.deepSleepMinutes +
        record.lightSleepMinutes +
        record.remSleepMinutes +
        record.awakeMinutes;

    return Column(
      children: [
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: row.$3,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(row.$1, style: const TextStyle(fontSize: 13.5)),
                ),
                Text(
                  _fmt(row.$2),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 42,
                  child: Text(
                    total > 0 ? '${(row.$2 * 100 / total).round()}%' : '–',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  static String _fmt(int minutes) {
    if (minutes < 60) return '${minutes}m';
    return '${minutes ~/ 60}h ${minutes % 60}m';
  }
}

/// Quality on the design scale: green, teal, amber, orange, red.
Color _qualityColor(int quality) {
  if (quality >= 80) return AppColors.teal;
  if (quality >= 60) return AppColors.phaseLight;
  if (quality >= 40) return AppColors.primary;
  if (quality >= 20) return AppColors.onPrimaryContainer;
  return AppColors.error;
}

String _formatDate(DateTime date) {
  final now = DateTime.now();
  final yesterday = now.subtract(const Duration(days: 1));

  if (date.year == now.year &&
      date.month == now.month &&
      date.day == now.day) {
    return 'Today';
  } else if (date.year == yesterday.year &&
      date.month == yesterday.month &&
      date.day == yesterday.day) {
    return 'Yesterday';
  } else {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${months[date.month - 1]} ${date.day}';
  }
}

String _fmtTime(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';