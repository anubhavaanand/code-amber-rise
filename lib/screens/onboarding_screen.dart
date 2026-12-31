import 'package:flutter/cupertino.dart';

import '../models/persona_preset.dart';
import '../services/preset_service.dart';
import '../theme/app_theme.dart';
import '../widgets/rise_button.dart';
import '../widgets/rise_ui.dart';

/// First-run onboarding.
///
/// Two questions only: who are you, and how much friction do you want in the
/// morning. The second step shows exactly what will change before anything is
/// written, so applying a preset is always a deliberate act.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onDone});

  /// Called after the preset has been applied and the user confirms.
  final VoidCallback onDone;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _step = 0;
  PersonaPreset? _selected;
  Friction _friction = Friction.normal;
  bool _saving = false;

  void _next() {
    if (_selected == null) return;
    setState(() {
      _friction = _selected!.friction;
      _step = 1;
    });
  }

  Future<void> _apply() async {
    final preset = _selected;
    if (preset == null) return;

    setState(() => _saving = true);
    try {
      await PresetService.applyPreset(preset);
      await PresetService.setFriction(_friction);
      // Push the preset into the running services (#121): reload sleep
      // settings and schedule/cancel the bedtime reminder right away.
      await PresetService.refreshRunningServices();
      if (!mounted) return;
      widget.onDone();
    } catch (e) {
      if (!mounted) return;
      showRiseAlert<void>(
        context: context,
        title: 'Couldn’t save settings',
        message: 'Failed to save settings: $e',
        actions: [
          riseAlertAction('OK', () => Navigator.of(context).pop(), isDefault: true),
        ],
      );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: AppColors.background,
      navigationBar: const RiseNavBar(
        title: 'Rise',
        automaticallyImplyLeading: false,
      ),
      child: SafeArea(
        child: _step == 0 ? _buildPersonaStep() : _buildReviewStep(),
      ),
    );
  }

  Widget _buildPersonaStep() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        Text('How do you want to wake up?', style: AppType.title1),
        const SizedBox(height: 8),
        Text(
          'Pick the one closest to your life. You can change it later, and every '
          'setting stays editable.',
          style: AppType.body.copyWith(color: AppColors.onSurfaceVariant),
        ),
        const SizedBox(height: 20),
        RiseGroupedList(
          children: [
            for (final preset in presets)
              RiseRow(
                leading: Text(preset.icon, style: const TextStyle(fontSize: 22)),
                title: preset.displayName,
                subtitle: preset.tagline,
                showChevron: false,
                trailing: _selected?.id == preset.id
                    ? const Icon(
                        CupertinoIcons.check_mark,
                        size: 20,
                        color: AppColors.primary,
                      )
                    : null,
                onTap: () => setState(() => _selected = preset),
              ),
          ],
        ),
        const SizedBox(height: 24),
        RiseButton.primary(
          label: 'Continue',
          expand: true,
          onPressed: _selected == null ? null : _next,
        ),
      ],
    );
  }

  Widget _buildReviewStep() {
    final preset = _selected!;
    final changes = preset.defaults.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        Text('Here is what ${preset.displayName} sets', style: AppType.title1),
        const SizedBox(height: 8),
        Text(
          'Nothing is written until you confirm. After this you can change any of '
          'it in Settings.',
          style: AppType.body.copyWith(color: AppColors.onSurfaceVariant),
        ),
        const SizedBox(height: 20),
        RiseGroupedList(
          children: [
            for (final entry in changes)
              RiseRow(
                title: _humanize(entry.key),
                value: _format(entry.value),
                showChevron: false,
              ),
          ],
        ),
        const SizedBox(height: 24),
        Text('Morning friction', style: AppType.title3),
        const SizedBox(height: 4),
        Text(
          'How much effort it takes to dismiss the alarm. This is independent of '
          'your persona, and you can change it any time.',
          style: AppType.footnote.copyWith(color: AppColors.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        RiseSegmented<Friction>(
          items: const {
            Friction.low: 'Low',
            Friction.normal: 'Normal',
            Friction.high: 'High',
          },
          value: _friction,
          onChanged: (value) => setState(() => _friction = value),
        ),
        const SizedBox(height: 28),
        Row(
          children: [
            RiseButton.ghost(
              label: 'Back',
              onPressed: _saving ? null : () => setState(() => _step = 0),
            ),
            const Spacer(),
            RiseButton.primary(
              label: _saving ? 'Saving…' : 'Start using Rise',
              onPressed: _saving ? null : _apply,
            ),
          ],
        ),
      ],
    );
  }

  static String _humanize(String key) {
    final words = key
        .replaceAll('_enabled', '')
        .replaceAll('_minutes', ' (min)')
        .replaceAll('_seconds', ' (s)')
        .replaceAll('_hours', ' (h)')
        .split('_');
    final text = words.join(' ');
    return text.isEmpty ? key : text[0].toUpperCase() + text.substring(1);
  }

  static String _format(Object value) {
    if (value is bool) return value ? 'On' : 'Off';
    if (value is double) return value.toStringAsFixed(1);
    return '$value';
  }
}
