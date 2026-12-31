import 'package:flutter/material.dart';
import 'package:isar/isar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/sleep_record.dart';
import '../services/log.dart';
import '../services/sleep_analytics.dart';
import '../theme/app_theme.dart';
import '../widgets/rise_button.dart';
import '../widgets/rise_ui.dart';
import 'stats_screen.dart';

/// The You tab.
///
/// Answers "how am I doing over time?" - the score, the streak, the averages
/// and the rhythm (sleep debt, chronotype, social jetlag), computed from the
/// sleep records that actually exist.
///
/// Alarm-side statistics (snoozes, wake delay, mission time) live on
/// StatsScreen, which reads AlarmStats directly.
class YouTab extends StatefulWidget {
  const YouTab({super.key, required this.isar});

  final Isar isar;

  @override
  State<YouTab> createState() => _YouTabState();
}

class _YouTabState extends State<YouTab> {
  List<SleepRecord> _records = [];
  double _goalHours = 8.0;
  bool _loading = true;
  bool _loadError = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final records = await widget.isar.sleepRecords
          .where()
          .sortByBedTimeDesc()
          .findAll();
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _records = records;
        _goalHours = prefs.getDouble('sleep_goal_hours') ?? 8.0;
        _loadError = false;
        _loading = false;
      });
    } catch (e, st) {
      // A SharedPreferences or Isar failure must not leave the tab spinning
      // forever (#190); show a retry state instead.
      logError('❌ Error loading You tab: $e\n$st');
      if (!mounted) return;
      setState(() {
        _loadError = true;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError) {
      return Center(
        child: RiseEmptyState(
          icon: Icons.error_outline,
          title: 'Could not load your stats',
          subtitle:
              'Something went wrong while reading your data. Tap Retry to try again.',
          action: RiseButton.primary(
            label: 'Retry',
            icon: Icons.refresh,
            onPressed: () {
              setState(() {
                _loadError = false;
                _loading = true;
              });
              _load();
            },
          ),
        ),
      );
    }

    final stats = _Stats.from(_records, _goalHours);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          _ScoreCard(stats: stats),
          const _SectionHeader('Streak'),
          _StreakCard(stats: stats),
          const _SectionHeader('Averages'),
          _AveragesCard(stats: stats),
          const _SectionHeader('Rhythm'),
          _RhythmCard(records: _records, goalHours: _goalHours),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => StatsScreen(isar: widget.isar)),
            ),
            icon: const Icon(Icons.insights_outlined, size: 18),
            label: const Text('Open full stats'),
          ),
        ],
      ),
    );
  }
}


/// A sleep shorter than this is treated as a nap rather than a night
/// (#60, #61). The app does not persist a nap flag on SleepRecord.
const int minNightSleepMinutes = 180;

/// Whether [record] counts as a night's sleep for the You tab.
bool isNightSleep(SleepRecord record) =>
    record.totalSleepMinutes >= minNightSleepMinutes;

/// Calendar-night key for a sleep record: bedtimes after noon belong to that
/// date, bedtimes before noon (e.g. 01:00) belong to the previous night.
DateTime nightOf(SleepRecord record) {
  final d = record.bedTime;
  final date = DateTime.utc(d.year, d.month, d.day);
  return d.hour < 12 ? date.subtract(const Duration(days: 1)) : date;
}

/// Current and best runs of consecutive nights that met [goalMinutes],
/// counting each calendar night once and ignoring naps (#61).
({int current, int best}) nightStreaks(
  Iterable<SleepRecord> records,
  double goalMinutes, {
  DateTime? now,
}) {
  final totals = <DateTime, int>{};
  for (final r in records) {
    if (!isNightSleep(r)) continue;
    final key = nightOf(r);
    totals[key] = (totals[key] ?? 0) + r.totalSleepMinutes;
  }
  if (totals.isEmpty) return (current: 0, best: 0);

  final today = now ?? DateTime.now();
  var anchor = DateTime.utc(today.year, today.month, today.day);
  if (!totals.containsKey(anchor)) {
    anchor = anchor.subtract(const Duration(days: 1));
  }
  var current = 0;
  var cursor = anchor;
  while ((totals[cursor] ?? 0) >= goalMinutes) {
    current++;
    cursor = cursor.subtract(const Duration(days: 1));
  }

  final keys = totals.keys.toList()..sort();
  var best = 0;
  var run = 0;
  DateTime? prev;
  for (final key in keys) {
    final met = totals[key]! >= goalMinutes;
    if (!met) {
      run = 0;
    } else if (prev != null && key.difference(prev).inDays == 1) {
      run++;
    } else {
      run = 1;
    }
    if (met && run > best) best = run;
    prev = key;
  }
  return (current: current, best: best);
}

/// Everything the tab shows, computed once from the record list.
class _Stats {
  _Stats({
    required this.nights,
    required this.avgQuality,
    required this.avgMinutes,
    required this.bestMinutes,
    required this.streak,
    required this.bestStreak,
    required this.avgDeep,
    required this.avgRem,
    required this.lastNight,
  });

  final int nights;
  final double avgQuality;
  final double avgMinutes;
  final int bestMinutes;
  final int streak;
  final int bestStreak;
  final double avgDeep;
  final double avgRem;
  final SleepRecord? lastNight;

  factory _Stats.from(List<SleepRecord> records, double goalHours) {
    // Naps are not nights: keep them out of the night averages, streaks and
    // the "last night" summary (#60, #61).
    final nights = records.where(isNightSleep).toList();
    if (nights.isEmpty) {
      return _Stats(
        nights: 0,
        avgQuality: 0,
        avgMinutes: 0,
        bestMinutes: 0,
        streak: 0,
        bestStreak: 0,
        avgDeep: 0,
        avgRem: 0,
        lastNight: null,
      );
    }

    final goalMinutes = goalHours * 60;

    var qualitySum = 0.0;
    var minutesSum = 0.0;
    var deepSum = 0.0;
    var remSum = 0.0;
    var best = 0;

    for (final r in nights) {
      qualitySum += r.sleepQuality;
      final m = r.totalSleepMinutes;
      minutesSum += m;
      deepSum += r.deepSleepMinutes;
      remSum += r.remSleepMinutes;
      if (m > best) best = m;
    }

    final streaks = nightStreaks(records, goalMinutes);
    final recent = nights.reduce((a, b) => a.bedTime.isAfter(b.bedTime) ? a : b);
    final n = nights.length;

    return _Stats(
      nights: n,
      avgQuality: qualitySum / n,
      avgMinutes: minutesSum / n,
      bestMinutes: best,
      streak: streaks.current,
      bestStreak: streaks.best,
      avgDeep: deepSum / n,
      avgRem: remSum / n,
      lastNight: recent,
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Text(
          title.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.1,
            color: AppColors.onSurfaceVariant,
          ),
        ),
      );
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({required this.stats});

  final _Stats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (stats.nights == 0) {
      return const _EmptyCard(
        icon: Icons.insights_outlined,
        title: 'Nothing to score yet',
        subtitle: 'Track a few nights and your score appears here.',
      );
    }

    final score = stats.avgQuality.round();
    final color = score >= 80
        ? AppColors.primary
        : score >= 50
            ? AppColors.teal
            : AppColors.error;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Row(
          children: [
            _Ring(score: score, color: color),
            const SizedBox(width: 22),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Sleep score', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    _verdict(score),
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.35,
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${stats.nights} night${stats.nights == 1 ? '' : 's'} tracked',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.onSurfaceFaint,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _verdict(int score) {
    if (score >= 85) return 'Excellent. Your body is getting what it needs.';
    if (score >= 70) return 'Good. A little more consistency would help.';
    if (score >= 50) return 'Fair. Your sleep is irregular.';
    return 'Poor. Worth looking at your bedtime.';
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.score, required this.color});

  final int score;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 84,
      height: 84,
      child: CustomPaint(
        painter: _RingPainter(score: score, color: color),
        child: Center(
          child: Text(
            '$score',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.score, required this.color});

  final int score;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = 7.0;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );

    final track = Paint()
      ..color = AppColors.surfaceHigh
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 6.28318, false, track);

    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, -1.5708, 6.28318 * (score / 100), false, fill);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.score != score || old.color != color;
}

class _StreakCard extends StatelessWidget {
  const _StreakCard({required this.stats});

  final _Stats stats;

  @override
  Widget build(BuildContext context) {
    if (stats.nights == 0) {
      return const _EmptyCard(
        icon: Icons.local_fire_department_outlined,
        title: 'No streak yet',
        subtitle: 'A streak starts the first night you hit your goal.',
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          children: [
            _Stat(
              value: '${stats.streak}',
              label: 'Current',
              color: stats.streak > 0 ? AppColors.primary : AppColors.onSurfaceVariant,
            ),
            const _Divider(),
            _Stat(value: '${stats.bestStreak}', label: 'Best'),
            const _Divider(),
            _Stat(
              value: '${stats.avgMinutes ~/ 60}h ${stats.avgMinutes % 60}m',
              label: 'Average',
            ),
          ],
        ),
      ),
    );
  }
}

class _AveragesCard extends StatelessWidget {
  const _AveragesCard({required this.stats});

  final _Stats stats;

  @override
  Widget build(BuildContext context) {
    if (stats.nights == 0) {
      return const _EmptyCard(
        icon: Icons.bar_chart_outlined,
        title: 'No averages yet',
        subtitle: 'These fill in as you track more nights.',
      );
    }

    final deepPct = stats.avgMinutes > 0 ? stats.avgDeep / stats.avgMinutes : 0;
    final remPct = stats.avgMinutes > 0 ? stats.avgRem / stats.avgMinutes : 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Column(
          children: [
            _Row(label: 'Best night', value: _fmt(stats.bestMinutes)),
            _Row(label: 'Average deep', value: '${(deepPct * 100).round()}%'),
            _Row(label: 'Average REM', value: '${(remPct * 100).round()}%'),
            _Row(
              label: 'Last night',
              value: stats.lastNight == null
                  ? '–'
                  : _fmt(stats.lastNight!.totalSleepMinutes),
              last: true,
            ),
          ],
        ),
      ),
    );
  }

  static String _fmt(int minutes) =>
      minutes < 60 ? '${minutes}m' : '${minutes ~/ 60}h ${minutes % 60}m';
}

class _RhythmCard extends StatelessWidget {
  const _RhythmCard({required this.records, required this.goalHours});

  final List<SleepRecord> records;
  final double goalHours;

  @override
  Widget build(BuildContext context) {
    if (records.isEmpty) {
      return const _EmptyCard(
        icon: Icons.wb_twilight_outlined,
        title: 'No rhythm yet',
        subtitle: 'Sleep debt, chronotype and social jetlag appear after a few '
            'tracked nights.',
      );
    }

    final goalMinutes = (goalHours * 60).round();
    final debtMinutes = SleepAnalytics.sleepDebtMinutes(
      records,
      goalMinutes: goalMinutes,
    );
    final avgDeficit = SleepAnalytics.averageNightlyDeficitMinutes(
      records,
      goalMinutes: goalMinutes,
    );
    final chronotype = SleepAnalytics.chronotype(records);
    final midpoint = SleepAnalytics.averageMidpointLabel(records);
    final jetlag = SleepAnalytics.socialJetlagLabel(records);

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _RhythmRow(
              label: 'Sleep debt',
              value: _debtLabel(debtMinutes),
              detail: _deficitDetail(avgDeficit, goalHours),
            ),
            const Divider(height: 1),
            _RhythmRow(
              label: 'Chronotype',
              value: chronotype.label,
              detail: 'Average sleep midpoint $midpoint',
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                chronotype.advice,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.35,
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ),
            const Divider(height: 1),
            _RhythmRow(
              label: 'Social jetlag',
              value: jetlag,
              detail: 'Gap between rest-day and work-day sleep midpoints',
            ),
          ],
        ),
      ),
    );
  }

  /// Sleep debt as "1h 20m" / "45m" / "None".
  static String _debtLabel(int minutes) {
    if (minutes <= 0) return 'None';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h == 0) return '${m}m';
    if (m == 0) return '${h}h';
    return '${h}h ${m}m';
  }

  static String _deficitDetail(double avgDeficitMinutes, double goalHours) {
    final goal = goalHours == goalHours.roundToDouble()
        ? goalHours.round().toString()
        : goalHours.toStringAsFixed(1);
    final rounded = avgDeficitMinutes.round();
    if (rounded == 0) {
      return 'Average night matches your ${goal}h goal';
    }
    final amount = rounded.abs();
    final label = amount < 60
        ? '${amount}m'
        : '${amount ~/ 60}h ${amount % 60}m';
    return rounded > 0
        ? 'Average night is $label short of your ${goal}h goal'
        : 'Average night is $label over your ${goal}h goal';
  }
}

class _RhythmRow extends StatelessWidget {
  const _RhythmRow({
    required this.label,
    required this.value,
    required this.detail,
  });

  final String label;
  final String value;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(label, style: const TextStyle(fontSize: 13.5)),
              const Spacer(),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.teal,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            detail,
            style: TextStyle(fontSize: 11.5, color: AppColors.onSurfaceFaint),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.color});

  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: color ?? AppColors.onSurface,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(fontSize: 11, color: AppColors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Container(
        width: 1,
        height: 34,
        color: AppColors.outline,
      );
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, this.last = false});

  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: last
          ? null
          : const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.outline)),
            ),
      child: Row(
        children: [
          Text(label, style: const TextStyle(fontSize: 13.5)),
          const Spacer(),
          Text(
            value,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Icon(icon, color: AppColors.onSurfaceVariant, size: 22),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 14.5)),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}