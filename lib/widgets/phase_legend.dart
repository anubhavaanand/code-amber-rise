import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The sleep phases shown in the hypnogram and breakdown — awake, light and
/// deep. REM is not included: actigraphy cannot observe it (#153).
enum LegendPhase { awake, light, deep }

/// Maps a phase to its legend colour.
Color legendColor(LegendPhase phase) {
  switch (phase) {
    case LegendPhase.awake:
      return AppColors.phaseAwake;
    case LegendPhase.light:
      return AppColors.phaseLight;
    case LegendPhase.deep:
      return AppColors.phaseDeep;
  }
}

/// The label for a phase, matching the wording used in the breakdown rows.
String legendLabel(LegendPhase phase) {
  switch (phase) {
    case LegendPhase.awake:
      return 'Awake';
    case LegendPhase.light:
      return 'Light';
    case LegendPhase.deep:
      return 'Deep';
  }
}

/// One dot and its label.
class PhaseLegendItem extends StatelessWidget {
  const PhaseLegendItem({
    super.key,
    required this.phase,
    this.color,
  });

  final LegendPhase phase;

  /// Overrides the dot colour, for screens that render the phase palette
  /// differently (for example a monochrome or alternate-palette variant).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color ?? legendColor(phase),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          legendLabel(phase),
          style: const TextStyle(
            fontSize: 11,
            color: AppColors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// The full phase legend, in hypnogram order.
class PhaseLegend extends StatelessWidget {
  const PhaseLegend({super.key, this.gap = 14});

  /// Horizontal gap between items.
  final double gap;

  @override
  Widget build(BuildContext context) {
    const phases = [
      LegendPhase.awake,
      LegendPhase.light,
      LegendPhase.deep,
    ];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < phases.length; i++) ...[
          if (i > 0) SizedBox(width: gap),
          PhaseLegendItem(phase: phases[i]),
        ],
      ],
    );
  }
}
