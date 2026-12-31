import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/sleep_record.dart';
import '../theme/app_theme.dart';

/// A hypnogram: sleep depth over time, as a staircase.
///
/// Phases are the shared [SleepPhase] enum, classified with the same
/// thresholds the tracking service records (#62). REM is not drawn: actigraphy
/// cannot observe it (#153), so the graph only shows awake / light / deep.
///
/// [movement] is the recorded movement intensity per bucket. When
/// [timestamps] (epoch ms of each bucket's start, #154) is supplied the bars
/// are placed at their real wall-clock time, so throttled or partial buckets
/// do not shift the rest of the night; without it the bars are evenly spaced.
class Hypnogram extends StatelessWidget {
  const Hypnogram({
    super.key,
    required this.movement,
    this.timestamps = const [],
    this.height = 150,
  });

  final List<double> movement;
  final List<int> timestamps;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: CustomPaint(
        painter: _HypnogramPainter(
          movement: movement,
          timestamps: timestamps,
        ),
      ),
    );
  }
}

class _HypnogramPainter extends CustomPainter {
  _HypnogramPainter({required this.movement, required this.timestamps});

  final List<double> movement;
  final List<int> timestamps;

  /// Top to bottom: awake, light, deep.
  static const _order = [
    SleepPhase.awake,
    SleepPhase.light,
    SleepPhase.deep,
  ];

  static Color _color(SleepPhase phase) => Color(phase.color);

  @override
  void paint(Canvas canvas, Size size) {
    final data = movement;
    if (data.isEmpty) {
      _paintEmpty(canvas, size);
      return;
    }

    const padTop = 10.0;
    const padBottom = 10.0;
    final usable = size.height - padTop - padBottom;
    final rowHeight = usable / _order.length;

    double yFor(SleepPhase phase) {
      final index = _order.indexOf(phase);
      return padTop + rowHeight * index + rowHeight / 2;
    }

    final gridPaint = Paint()
      ..color = AppColors.outline
      ..strokeWidth = 1;
    for (var i = 1; i < _order.length; i++) {
      final y = padTop + rowHeight * i;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final phases = [
      for (final value in data) SleepPhase.fromMovement(value),
    ];

    // Time extent of the record: first bucket start to last bucket start plus
    // the typical bucket length. Without timestamps each sample is equal width.
    final List<double> starts;
    final List<double> ends;
    if (timestamps.length == data.length && timestamps.isNotEmpty) {
      // Nominal bucket length is the median gap between samples, falling back
      // to the tracker's 10-minute grid for a single bucket.
      final gaps = <int>[];
      for (var i = 1; i < timestamps.length; i++) {
        final gap = timestamps[i] - timestamps[i - 1];
        if (gap > 0) gaps.add(gap);
      }
      final bucket = gaps.isEmpty ? 10 * 60 * 1000 : gaps[gaps.length ~/ 2];
      final first = timestamps.first;
      final last = timestamps.last + bucket;
      final span = math.max(1, last - first).toDouble();
      starts = [
        for (final t in timestamps) (t - first) / span * size.width,
      ];
      ends = [
        for (var i = 0; i < timestamps.length; i++)
          (math.min(timestamps[i] + bucket, last) - first) / span * size.width,
      ];
    } else {
      final step = size.width / data.length;
      starts = [for (var i = 0; i < data.length; i++) i * step];
      ends = [for (var i = 0; i < data.length; i++) (i + 1) * step];
    }

    // Draw each contiguous run of the same phase in one paint call.
    var runStart = 0;
    var runPhase = phases.first;

    void flush(int endExclusive) {
      if (runPhase == SleepPhase.unknown || endExclusive <= runStart) return;
      final x1 = starts[runStart];
      final x2 = ends[endExclusive - 1];
      final paint = Paint()
        ..color = _color(runPhase)
        ..strokeWidth = math.max(3.0, math.min(x2 - x1, 14.0))
        ..strokeCap = StrokeCap.round;
      final y = yFor(runPhase);
      canvas.drawLine(Offset(x1 + 2, y), Offset(math.max(x1 + 2, x2 - 2), y),
          paint);
    }

    for (var i = 1; i <= phases.length; i++) {
      final phase = i < phases.length ? phases[i] : SleepPhase.unknown;
      if (phase != runPhase) {
        flush(i);
        runStart = i;
        runPhase = phase;
      }
    }
  }

  void _paintEmpty(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.surfaceHigh
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(8)),
      paint,
    );
  }

  @override
  bool shouldRepaint(_HypnogramPainter oldDelegate) =>
      oldDelegate.movement.length != movement.length ||
      oldDelegate.timestamps.length != timestamps.length ||
      !_sameValues(oldDelegate.movement, movement) ||
      !_sameInts(oldDelegate.timestamps, timestamps);
}

bool _sameValues(List<double> a, List<double> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _sameInts(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
