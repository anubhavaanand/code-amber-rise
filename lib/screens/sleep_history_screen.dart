import 'package:flutter/material.dart';
import 'package:isar/isar.dart';

import '../models/sleep_record.dart';
import '../theme/app_theme.dart';
import '../widgets/rise_ui.dart';
import '../widgets/sleep_history_card.dart';

class SleepHistoryScreen extends StatefulWidget {
  const SleepHistoryScreen({
    Key? key,
    required this.isar,
  }) : super(key: key);

  final Isar isar;

  @override
  State<SleepHistoryScreen> createState() => _SleepHistoryScreenState();
}

class _SleepHistoryScreenState extends State<SleepHistoryScreen> {
  List<SleepRecord> _records = [];
  bool _isLoading = true;

  int _avgQuality = 0;
  int _avgDuration = 0;
  int _weeklyAvgQuality = 0;

  /// Index of the expanded card in `_records`, or null when all are collapsed.
  int? _expandedIndex;

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    final records = await widget.isar.sleepRecords
        .where()
        .sortByBedTimeDesc()
        .findAll();

    // The screen may have been popped while the query was running (#54).
    if (!mounted) return;

    var avgQuality = 0;
    var avgDuration = 0;
    var weeklyAvgQuality = 0;
    if (records.isNotEmpty) {
      var totalQuality = 0;
      var totalDuration = 0;
      for (final record in records) {
        totalQuality += record.sleepQuality;
        totalDuration += record.totalSleepMinutes;
      }
      avgQuality = totalQuality ~/ records.length;
      avgDuration = totalDuration ~/ records.length;

      final weekAgo = DateTime.now().subtract(const Duration(days: 7));
      final weekly = records.where((r) => r.bedTime.isAfter(weekAgo)).toList();
      if (weekly.isNotEmpty) {
        var weeklyTotal = 0;
        for (final r in weekly) {
          weeklyTotal += r.sleepQuality;
        }
        weeklyAvgQuality = weeklyTotal ~/ weekly.length;
      }
    }

    setState(() {
      _records = records;
      _avgQuality = avgQuality;
      _avgDuration = avgDuration;
      _weeklyAvgQuality = weeklyAvgQuality;
      _isLoading = false;
      if (_expandedIndex != null && _expandedIndex! >= records.length) {
        _expandedIndex = null;
      }
    });
  }

  /// Delete one night after confirmation, then reload so the averages and
  /// weekly chart are recalculated from the remaining records (#192).
  Future<void> _deleteRecord(int index) async {
    final record = _records[index];
    final confirmed = await showRiseConfirm(
      context: context,
      title: 'Delete this sleep record?',
      message: 'It will be removed from your history and averages.',
      cancelLabel: 'Cancel',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    try {
      await widget.isar.writeTxn(() => widget.isar.sleepRecords.delete(record.id));
      if (!mounted) return;
      setState(() {
        if (_expandedIndex == index) {
          _expandedIndex = null;
        } else if (_expandedIndex != null && _expandedIndex! > index) {
          _expandedIndex = _expandedIndex! - 1;
        }
      });
      await _loadRecords();
    } catch (e) {
      if (!mounted) return;
      showRiseToast(
        context,
        'Could not delete this record: $e',
        icon: Icons.error_outline,
        color: AppColors.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Sleep History'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _records.isEmpty
              ? const _EmptyState()
              : _buildContent(),
    );
  }

  Widget _buildContent() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildStatsRow(),
          const SizedBox(height: 24),
          _buildWeeklyChart(),
          const SizedBox(height: 24),
          Text(
            'RECENT SLEEP',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.1,
              color: AppColors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < _records.length && i < 30; i++)
            SleepHistoryCard(
              key: ValueKey(_records[i].id),
              record: _records[i],
              expanded: _expandedIndex == i,
              onToggle: () => setState(
                () => _expandedIndex = _expandedIndex == i ? null : i,
              ),
              onDelete: () => _deleteRecord(i),
            ),
        ],
      ),
    );
  }

  Widget _buildStatsRow() {
    return Row(
      children: [
        Expanded(
          child: _StatCard(
            label: 'Avg Quality',
            value: '$_avgQuality%',
            accent: AppColors.teal,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatCard(
            label: 'Avg Duration',
            value: '${_avgDuration ~/ 60}h ${_avgDuration % 60}m',
            accent: AppColors.phaseDeep,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatCard(
            label: 'This Week',
            value: '$_weeklyAvgQuality%',
            accent: AppColors.primary,
          ),
        ),
      ],
    );
  }

  Widget _buildWeeklyChart() {
    final now = DateTime.now();
    final weekData = <_DayQuality>[];

    for (var i = 6; i >= 0; i--) {
      final day = now.subtract(Duration(days: i));
      final dayRecords = _records
          .where((r) =>
              r.bedTime.year == day.year &&
              r.bedTime.month == day.month &&
              r.bedTime.day == day.day)
          .toList();

      weekData.add(_DayQuality(
        day: _dayName(day),
        quality: dayQuality(dayRecords),
      ));
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Sleep Quality This Week',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 150,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: weekData.map((data) {
                  final quality = data.quality;
                  final heightFactor = quality / 100;

                  return Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (quality > 0)
                        Text(
                          '$quality%',
                          style: TextStyle(
                            color: AppColors.onSurfaceVariant,
                            fontSize: 10,
                          ),
                        ),
                      const SizedBox(height: 4),
                      AnimatedContainer(
                        duration: AppMotion.adapt(context, AppMotion.large),
                        curve: Curves.easeOutCubic,
                        width: 30,
                        height: (120 * heightFactor).clamp(8, 120),
                        decoration: BoxDecoration(
                          color: quality > 0 ? AppColors.teal : AppColors.surfaceHigh,
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        data.day,
                        style: TextStyle(
                          color: AppColors.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _dayName(DateTime date) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return days[date.weekday - 1];
  }
}

class _DayQuality {
  const _DayQuality({required this.day, required this.quality});

  final String day;
  final int quality;
}

/// The sleep quality to chart for one calendar day.
///
/// A day can hold several records — a nap plus the main night, or a split
/// session — and the weekly chart used to read `dayRecords.first`, i.e.
/// whichever record Isar happened to return first. That could chart a nap's
/// quality instead of the night's. The main night is the longest session, so
/// pick that one (#191).
int dayQuality(List<SleepRecord> dayRecords) {
  if (dayRecords.isEmpty) return 0;
  return dayRecords
      .reduce((a, b) => b.totalSleepMinutes > a.totalSleepMinutes ? b : a)
      .sleepQuality;
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                color: accent,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.onSurfaceVariant,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.bedtime_outlined,
              size: 56,
              color: AppColors.onSurfaceGhost,
            ),
            const SizedBox(height: 16),
            Text(
              'No sleep records yet',
              style: TextStyle(
                color: AppColors.onSurfaceVariant,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Start tracking your sleep to see your history',
              style: TextStyle(
                color: AppColors.onSurfaceFaint,
                fontSize: 12,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
