import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show TimeOfDay;

import '../models/persona_preset.dart';
import '../services/notification_service.dart';
import '../services/preset_service.dart';
import '../services/sleep_tracking_service.dart';
import '../theme/app_theme.dart';
import '../widgets/rise_ui.dart';
import '../widgets/wheel_time_picker.dart';

/// Settings.
///
/// Grouped by the question the user is asking, not by the app's internals, and
/// searchable - with hundreds of settings in the reference implementation,
/// search is the difference between "feature-heavy" and "unusable".
///
/// Every row here writes to a store that something actually reads. Rows that
/// would only set a local variable are deliberately absent.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  PersonaPreset? _preset;
  Friction _friction = Friction.normal;

  bool _autoTracking = false;
  bool _bedtimeReminder = false;
  TimeOfDay _bedtime = const TimeOfDay(hour: 22, minute: 0);

  bool _loading = true;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final preset = await PresetService.activePreset();
    final friction = await PresetService.friction();
    final service = SleepTrackingService.instance;

    if (!mounted) return;
    setState(() {
      _preset = preset;
      _friction = friction;
      _autoTracking = service.autoSleepTrackingEnabled;
      _bedtimeReminder = service.bedtimeReminderEnabled;
      _bedtime = service.bedtime;
      _loading = false;
    });
  }

  Future<void> _setAutoTracking(bool value) async {
    riseHaptic();
    await SleepTrackingService.instance.saveSettings(autoSleepTracking: value);
    if (mounted) setState(() => _autoTracking = value);
  }

  Future<void> _setBedtimeReminder(bool value) async {
    riseHaptic();
    await SleepTrackingService.instance
        .saveSettings(bedtimeReminder: value);
    if (value) {
      await NotificationService.scheduleBedtimeReminder(_bedtime);
    } else {
      await NotificationService.cancelBedtimeReminder();
    }
    if (mounted) setState(() => _bedtimeReminder = value);
  }

  Future<void> _pickBedtime() async {
    final picked = await showRiseTimePicker(
      context,
      initial: _bedtime,
      title: 'Bedtime',
    );
    if (picked == null) return;
    await SleepTrackingService.instance.saveSettings(bedtime: picked);
    if (_bedtimeReminder) {
      await NotificationService.scheduleBedtimeReminder(picked);
    }
    if (mounted) setState(() => _bedtime = picked);
  }

  Future<void> _setFriction(Friction friction) async {
    riseHaptic();
    await PresetService.setFriction(friction);
    if (mounted) setState(() => _friction = friction);
  }

  Future<void> _pickPreset() async {
    final selected = await showRiseChoiceSheet<PersonaPreset>(
      context: context,
      title: 'Persona',
      selected: _preset,
      choices: [
        for (final p in presets)
          RiseChoice(
            value: p,
            label: p.displayName,
            subtitle: p.tagline,
            leading: Text(p.icon, style: const TextStyle(fontSize: 20)),
          ),
      ],
    );

    if (selected == null || !mounted) return;

    // Selecting a persona overwrites settings, so show what changes and
    // apply only after the user confirms (#118).
    final changes = await PresetService.changesFor(selected);
    if (!mounted) return;
    const maxShown = 3;
    final shown = changes.take(maxShown).toList();
    if (changes.length > maxShown) {
      shown.add('and ${changes.length - maxShown} more');
    }
    final confirmed = await showRiseConfirm(
      context: context,
      title: 'Switch to ${selected.displayName}?',
      message: changes.isEmpty
          ? 'Your settings already match this persona. Its morning friction '
              'will be set to ${selected.friction.name}.'
          : 'This replaces these settings with the ${selected.displayName} '
              'defaults:\n\n${shown.join('\n')}',
      confirmLabel: 'Apply defaults',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await PresetService.applyPreset(selected);
    // Same as onboarding: the preset must reach the running services (#121).
    await PresetService.refreshRunningServices();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const CupertinoPageScaffold(
        backgroundColor: AppColors.background,
        navigationBar: RiseNavBar(title: 'Settings'),
        child: RiseLoading(),
      );
    }

    final groups = _visibleGroups();

    return CupertinoPageScaffold(
      backgroundColor: AppColors.background,
      navigationBar: const RiseNavBar(title: 'Settings'),
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                RiseSearchField(
                  controller: _searchController,
                  placeholder: 'Search settings',
                  onChanged: (v) {
                    _debounce?.cancel();
                    _debounce = Timer(const Duration(milliseconds: 200), () {
                      setState(() => _query = v);
                    });
                  },
                ),
                for (final group in groups) ...[
                  RiseSectionHeader(group.title),
                  RiseGroupedList(children: group.rows),
                ],
                if (groups.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: Center(
                      child: Text(
                        'Nothing matches "$_query"',
                        style: AppType.footnote
                            .copyWith(color: AppColors.onSurfaceVariant),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  List<_Group> _visibleGroups() {
    final q = _query.trim().toLowerCase();

    bool matches(String label, String keywords) {
      if (q.isEmpty) return true;
      return label.toLowerCase().contains(q) ||
          keywords.toLowerCase().contains(q);
    }

    final groups = <_Group>[];

    final personaRows = <Widget>[
      if (matches(
        'Persona',
        'persona preset student worker sleeper shift biohacker',
      ))
        RiseRow(
          title: 'Persona',
          value: _preset?.displayName ?? 'None',
          showChevron: true,
          onTap: _pickPreset,
        ),
      if (matches(
        'Morning friction',
        'friction adhd difficulty morning effort',
      ))
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Morning friction', style: AppType.body),
              const SizedBox(height: 4),
              Text(
                'How much effort it takes to dismiss the alarm. Independent of '
                'your persona.',
                style: AppType.footnote
                    .copyWith(color: AppColors.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              RiseSegmented<Friction>(
                items: const {
                  Friction.low: 'Low',
                  Friction.normal: 'Normal',
                  Friction.high: 'High',
                },
                value: _friction,
                onChanged: _setFriction,
              ),
            ],
          ),
        ),
    ];

    if (personaRows.isNotEmpty) {
      groups.add(_Group('Persona', personaRows));
    }

    final sleepRows = <Widget>[
      if (matches(
        'Automatic sleep tracking',
        'automatic sleep tracking start when you go to bed',
      ))
        RiseRow(
          icon: CupertinoIcons.moon_stars,
          title: 'Automatic sleep tracking',
          subtitle: 'Start tracking when you go to bed',
          showChevron: false,
          trailing: RiseSwitch(
            value: _autoTracking,
            onChanged: _setAutoTracking,
          ),
        ),
      if (matches(
        'Bedtime reminder',
        'bedtime reminder nudge when it is time for bed',
      ))
        RiseRow(
          icon: CupertinoIcons.bell,
          title: 'Bedtime reminder',
          subtitle: 'A nudge when it is time for bed',
          showChevron: false,
          trailing: RiseSwitch(
            value: _bedtimeReminder,
            onChanged: _setBedtimeReminder,
          ),
        ),
      if (matches('Bedtime', 'bedtime sleep time night'))
        RiseRow(
          icon: CupertinoIcons.clock,
          title: 'Bedtime',
          value: _fmtTime(_bedtime),
          onTap: _pickBedtime,
        ),
    ];

    if (sleepRows.isNotEmpty) {
      groups.add(_Group('Sleep tracking', sleepRows));
    }

    return groups;
  }

  static String _fmtTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

class _Group {
  const _Group(this.title, this.rows);
  final String title;
  final List<Widget> rows;
}
