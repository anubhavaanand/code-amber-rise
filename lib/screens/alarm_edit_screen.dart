import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show TimeOfDay, Tooltip;
import 'package:isar/isar.dart';

import '../models/alarm.dart';
import '../services/alarm_service.dart';
import '../theme/app_theme.dart';
import '../widgets/rise_ui.dart';
import '../widgets/wheel_time_picker.dart';

/// Create or edit one alarm.
///
/// Information architecture follows docs/product-design.md: the six settings
/// people actually change are visible, everything else is behind "Advanced".
/// The time is the large title so it collapses into the toolbar; the label is
/// an inline text field right under it, so naming an alarm never needs a dialog.
class AlarmEditScreen extends StatefulWidget {
  const AlarmEditScreen({
    super.key,
    required this.alarm,
    required this.isar,
    required this.isNew,
  });

  final Alarm alarm;
  final Isar isar;

  /// Whether this alarm has not been persisted yet. Passed explicitly by the
  /// caller instead of inferring it from the autoIncrement sentinel (#184).
  final bool isNew;

  @override
  State<AlarmEditScreen> createState() => _AlarmEditScreenState();
}

class _AlarmEditScreenState extends State<AlarmEditScreen> {
  static const List<Map<String, String>> _alarmSounds = [
    {'id': 'default', 'name': 'Default'},
    {'id': 'gentle_wake', 'name': 'Gentle wake'},
    {'id': 'energetic_morning', 'name': 'Energetic morning'},
    {'id': 'nature_birds', 'name': 'Nature birds'},
    {'id': 'classic_beep', 'name': 'Classic beep'},
  ];

  static const _weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  static const _difficultyNames = [
    '',
    'Gentle',
    'Easy',
    'Normal',
    'Hard',
    'Brutal',
  ];

  /// Longest alarm name the field accepts, so labels cannot overflow the
  /// alarms list or the notification title (#182).
  static const int _maxLabelLength = 40;

  late TextEditingController _labelController;
  late TimeOfDay _selectedTime;
  late MissionType _selectedMission;
  late int _difficulty;
  late bool _wakeUpCheck;
  late Set<int> _repeatDays;
  late String _selectedSound;
  late bool _vibrate;

  // Advanced.
  late bool _smartAlarm;
  late int _smartWindow;
  late bool _gentleWake;
  late int _gentleSeconds;
  late int _snoozeMinutes;
  late int _maxSnooze;

  bool _showAdvanced = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final alarm = widget.alarm;
    _labelController = TextEditingController(text: alarm.label);
    _selectedTime = TimeOfDay.fromDateTime(alarm.time);
    _selectedMission = alarm.missionType;
    _difficulty = alarm.missionDifficulty;
    _wakeUpCheck = alarm.wakeUpCheckEnabled;
    _repeatDays = alarm.repeatDays.toSet();
    _selectedSound = alarm.soundPath;
    _vibrate = alarm.vibrate;

    _smartAlarm = alarm.smartAlarmEnabled;
    _smartWindow = alarm.smartAlarmWindowMinutes;
    _gentleWake = alarm.gentleWakeEnabled;
    _gentleSeconds = alarm.gentleWakeDurationSeconds;
    _snoozeMinutes = alarm.snoozeDurationMinutes;
    _maxSnooze = alarm.maxSnoozeCount;
  }

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  String get _timeLabel {
    final h = _selectedTime.hour.toString().padLeft(2, '0');
    final m = _selectedTime.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Future<void> _pickTime() async {
    final picked = await showRiseTimePicker(
      context,
      initial: _selectedTime,
      title: 'Alarm time',
    );
    if (picked != null) setState(() => _selectedTime = picked);
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);

    try {
      final now = DateTime.now();
      final time = DateTime(
        now.year,
        now.month,
        now.day,
        _selectedTime.hour,
        _selectedTime.minute,
      );

      final label = _labelController.text.trim();
      widget.alarm
        ..time = time
        ..label = label.isEmpty ? 'Alarm' : label
        ..missionType = _selectedMission
        ..missionDifficulty = _difficulty
        ..wakeUpCheckEnabled = _wakeUpCheck
        ..repeatDays = (_repeatDays.toList()..sort())
        ..soundPath = _selectedSound
        ..vibrate = _vibrate
        ..smartAlarmEnabled = _smartAlarm
        ..smartAlarmWindowMinutes = _smartWindow
        ..gentleWakeEnabled = _gentleWake
        ..gentleWakeDurationSeconds = _gentleSeconds
        ..snoozeDurationMinutes = _snoozeMinutes
        ..maxSnoozeCount = _maxSnooze
        // A save starts a fresh cycle; yesterday's snooze count must not
        // carry over (#181).
        ..currentSnoozeCount = 0;

      // scheduleAlarm returns false (and rolls the alarm back) when the OS
      // refuses to arm it; it can still throw on a DB failure. Either way the
      // editor must not be left stuck with _saving true (#178).
      final scheduled = await AlarmService.scheduleAlarm(widget.alarm);

      if (!mounted) return;
      if (!scheduled) {
        setState(() => _saving = false);
        showRiseToast(
          context,
          'Could not arm this alarm. Check its permissions and try again.',
          icon: CupertinoIcons.exclamationmark_triangle_fill,
          color: AppColors.error,
        );
        return;
      }

      setState(() => _saving = false);
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showRiseToast(
        context,
        'Could not save this alarm: $e',
        icon: CupertinoIcons.exclamationmark_triangle_fill,
        color: AppColors.error,
      );
    }
  }

  Future<void> _delete() async {
    final confirmed = await showRiseConfirm(
      context: context,
      title: 'Delete this alarm?',
      message: 'This cannot be undone.',
      cancelLabel: 'Cancel',
      confirmLabel: 'Delete',
      destructive: true,
    );

    if (!confirmed || !mounted) return;
    try {
      await AlarmService.deleteAlarm(widget.alarm);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      // A failed delete must not silently leave the editor open as if the
      // alarm were gone (#179); surface the error and let the user retry.
      if (!mounted) return;
      showRiseToast(
        context,
        'Could not delete this alarm. Try again.',
        icon: CupertinoIcons.exclamationmark_triangle_fill,
        color: AppColors.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: AppColors.background,
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          CupertinoSliverNavigationBar(
            largeTitle: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _pickTime,
              child: Text(_timeLabel),
            ),
            backgroundColor: AppColors.background.withValues(alpha: 0.86),
            brightness: Brightness.dark,
            enableBackgroundFilterBlur: true,
            automaticBackgroundVisibility: true,
            border: const Border(
              bottom: BorderSide(
                color: AppColors.outline,
                width: AppColors.hairline,
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!widget.isNew)
                  RiseNavAction(
                    icon: CupertinoIcons.trash,
                    tooltip: 'Delete',
                    color: AppColors.error,
                    onPressed: _delete,
                  ),
                Tooltip(
                  message: 'Save',
                  child: CupertinoButton(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(
                      AppSizes.minTouchTarget,
                      AppSizes.minTouchTarget,
                    ),
                    pressedOpacity: 0.5,
                    onPressed: _save,
                    child: _saving
                        ? const CupertinoActivityIndicator(
                            radius: 9,
                            color: AppColors.primary,
                          )
                        : const Icon(
                            CupertinoIcons.check_mark,
                            size: 24,
                            color: AppColors.primary,
                          ),
                  ),
                ),
              ],
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CupertinoTextField(
                    controller: _labelController,
                    style: AppType.title2,
                    placeholder: 'Alarm name',
                    placeholderStyle:
                        AppType.title2.copyWith(color: AppColors.onSurfaceFaint),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: const BoxDecoration(),
                    cursorColor: AppColors.primary,
                    maxLines: 1,
                    // Cap the name so a very long label cannot overflow the
                    // alarms list or the notification title (#182).
                    maxLength: _maxLabelLength,
                  ),
                  const RiseSectionHeader('Repeat', top: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var i = 0; i < 7; i++)
                        _DayChip(
                          label: _weekdays[i],
                          selected: _repeatDays.contains(i),
                          onTap: () {
                            riseHaptic();
                            setState(() {
                              if (_repeatDays.contains(i)) {
                                _repeatDays.remove(i);
                              } else {
                                _repeatDays.add(i);
                              }
                            });
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      _repeatSummary(),
                      style: AppType.footnote
                          .copyWith(color: AppColors.onSurfaceVariant),
                    ),
                  ),
                  const RiseSectionHeader('Wake-up mission'),
                  _MissionPicker(
                    selected: _selectedMission,
                    onSelected: (m) {
                      riseHaptic();
                      setState(() => _selectedMission = m);
                    },
                  ),
                  const RiseSectionHeader('Primary'),
                  RiseGroupedList(
                    children: [
                      RiseRow(
                        icon: CupertinoIcons.speedometer,
                        title: 'Difficulty',
                        value: _difficultyLabel(_difficulty),
                        onTap: _pickDifficulty,
                      ),
                      RiseRow(
                        icon: CupertinoIcons.music_note,
                        title: 'Sound',
                        value: _soundName(_selectedSound),
                        onTap: _pickSound,
                      ),
                      RiseRow(
                        icon: CupertinoIcons.waveform,
                        title: 'Vibrate',
                        showChevron: false,
                        trailing: RiseSwitch(
                          value: _vibrate,
                          onChanged: (v) {
                            riseHaptic();
                            setState(() => _vibrate = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  RiseGroupedList(
                    children: [
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(
                          double.infinity,
                          AppSizes.rowHeight,
                        ),
                        pressedOpacity: 0.55,
                        onPressed: () =>
                            setState(() => _showAdvanced = !_showAdvanced),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Text('Advanced', style: AppType.body),
                              const Spacer(),
                              AnimatedRotation(
                                turns: _showAdvanced ? 0.5 : 0,
                                duration: AppMotion.adapt(
                                  context,
                                  AppMotion.small,
                                ),
                                child: const Icon(
                                  CupertinoIcons.chevron_down,
                                  size: 18,
                                  color: AppColors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  AnimatedCrossFade(
                    firstChild: const SizedBox(width: double.infinity),
                    secondChild: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: _buildAdvanced(),
                    ),
                    crossFadeState: _showAdvanced
                        ? CrossFadeState.showSecond
                        : CrossFadeState.showFirst,
                    duration: AppMotion.adapt(context, AppMotion.small),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAdvanced() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RiseGroupedList(
          children: [
            RiseRow(
              icon: CupertinoIcons.moon_stars,
              title: 'Smart alarm',
              subtitle: 'Wake in light sleep, up to $_smartWindow min early',
              showChevron: false,
              trailing: RiseSwitch(
                value: _smartAlarm,
                onChanged: (v) => setState(() => _smartAlarm = v),
              ),
            ),
            if (_smartAlarm)
              _StepperRow(
                label: 'Window',
                value: '$_smartWindow min',
                onMinus: () => setState(
                  () => _smartWindow = (_smartWindow - 5).clamp(0, 120),
                ),
                onPlus: () => setState(
                  () => _smartWindow = (_smartWindow + 5).clamp(0, 120),
                ),
              ),
            RiseRow(
              icon: CupertinoIcons.speaker_3,
              title: 'Gentle volume',
              subtitle: 'Starts quiet and rises over ${_gentleSeconds}s',
              showChevron: false,
              trailing: RiseSwitch(
                value: _gentleWake,
                onChanged: (v) => setState(() => _gentleWake = v),
              ),
            ),
            if (_gentleWake)
              _StepperRow(
                label: 'Ramp',
                value: '${_gentleSeconds}s',
                onMinus: () => setState(
                  () => _gentleSeconds = (_gentleSeconds - 15).clamp(15, 300),
                ),
                onPlus: () => setState(
                  () => _gentleSeconds = (_gentleSeconds + 15).clamp(15, 300),
                ),
              ),
            _StepperRow(
              label: 'Snooze length',
              value: '$_snoozeMinutes min',
              onMinus: () => setState(
                () => _snoozeMinutes = (_snoozeMinutes - 1).clamp(1, 30),
              ),
              onPlus: () => setState(
                () => _snoozeMinutes = (_snoozeMinutes + 1).clamp(1, 30),
              ),
            ),
            _StepperRow(
              label: 'Max snoozes',
              value: '$_maxSnooze',
              onMinus: () =>
                  setState(() => _maxSnooze = (_maxSnooze - 1).clamp(0, 10)),
              onPlus: () =>
                  setState(() => _maxSnooze = (_maxSnooze + 1).clamp(0, 10)),
            ),
            RiseRow(
              icon: CupertinoIcons.checkmark_shield,
              title: 'Wake-up check',
              subtitle: 'Confirm you are awake after dismissing',
              showChevron: false,
              trailing: RiseSwitch(
                value: _wakeUpCheck,
                onChanged: (v) => setState(() => _wakeUpCheck = v),
              ),
            ),
          ],
        ),
      ],
    );
  }

  String _repeatSummary() {
    if (_repeatDays.isEmpty) return 'One time';
    if (_repeatDays.length == 7) return 'Every day';
    if (_repeatDays.length == 5 &&
        !_repeatDays.contains(5) &&
        !_repeatDays.contains(6)) {
      return 'Weekdays';
    }
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final sorted = _repeatDays.toList()..sort();
    return sorted.map((d) => names[d]).join(', ');
  }

  String _difficultyLabel(int d) => _difficultyNames[d.clamp(0, 5)];

  String _soundName(String id) => _alarmSounds
      .firstWhere((s) => s['id'] == id, orElse: () => _alarmSounds.first)['name']!;

  Future<void> _pickDifficulty() async {
    final picked = await showRiseChoiceSheet<int>(
      context: context,
      title: 'Difficulty',
      selected: _difficulty,
      choices: [
        for (var i = 1; i <= 5; i++)
          RiseChoice(value: i, label: _difficultyNames[i]),
      ],
    );
    if (picked != null) setState(() => _difficulty = picked);
  }

  Future<void> _pickSound() async {
    final picked = await showRiseChoiceSheet<String>(
      context: context,
      title: 'Sound',
      selected: _selectedSound,
      choices: [
        for (final sound in _alarmSounds)
          RiseChoice(value: sound['id']!, label: sound['name']!),
      ],
    );
    if (picked != null) setState(() => _selectedSound = picked);
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: EdgeInsets.zero,
      // 44dp is the iOS HIG minimum touch target; seven 48dp chips (336dp)
      // would overflow the 328dp content row on a 360dp phone (#183). The
      // visual circle stays 36dp inside the larger hit area.
      minimumSize: const Size(44, 48),
      pressedOpacity: 0.6,
      onPressed: onTap,
      child: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? AppColors.primary : AppColors.surfaceHigh,
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.outline,
            width: AppColors.hairline,
          ),
        ),
        child: Text(
          label,
          style: AppType.footnoteSemibold.copyWith(
            color: selected ? AppColors.onPrimary : AppColors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _MissionPicker extends StatelessWidget {
  const _MissionPicker({required this.selected, required this.onSelected});

  final MissionType selected;
  final ValueChanged<MissionType> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: MissionType.values.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final mission = MissionType.values[i];
          final isSelected = mission == selected;
          return CupertinoButton(
            padding: EdgeInsets.zero,
            minimumSize: const Size(84, 88),
            pressedOpacity: 0.65,
            onPressed: () => onSelected(mission),
            child: Container(
              width: 84,
              height: 88,
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppColors.radiusButton),
                color: isSelected
                    ? AppColors.primaryContainer
                    : AppColors.surface,
                border: Border.all(
                  color: isSelected ? AppColors.primary : AppColors.outline,
                  width: isSelected ? 1.5 : AppColors.hairline,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    mission.icon,
                    style: const TextStyle(fontSize: 24),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    mission.displayName,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.caption2.copyWith(
                      fontWeight: FontWeight.w600,
                      color: isSelected
                          ? AppColors.onPrimaryContainer
                          : AppColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _StepperRow extends StatelessWidget {
  const _StepperRow({
    required this.label,
    required this.value,
    required this.onMinus,
    required this.onPlus,
  });

  final String label;
  final String value;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.rowHeight),
      child: Padding(
        padding: const EdgeInsets.only(left: 16, right: 8),
        child: Row(
          children: [
            Expanded(child: Text(label, style: AppType.body)),
            RiseIconButton(
              icon: CupertinoIcons.minus_circle,
              size: 24,
              color: AppColors.primary,
              semanticLabel: 'Decrease $label',
              onPressed: () {
                riseHaptic();
                onMinus();
              },
            ),
            SizedBox(
              width: 76,
              child: Text(
                value,
                textAlign: TextAlign.center,
                style: AppType.subhead.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            RiseIconButton(
              icon: CupertinoIcons.plus_circle,
              size: 24,
              color: AppColors.primary,
              semanticLabel: 'Increase $label',
              onPressed: () {
                riseHaptic();
                onPlus();
              },
            ),
          ],
        ),
      ),
    );
  }
}
