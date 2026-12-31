import 'package:flutter/material.dart' show TimeOfDay;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/persona_preset.dart';
import 'log.dart';
import 'notification_service.dart';
import 'sleep_tracking_service.dart';

/// Applies persona presets to the settings store.
///
/// A preset is applied **once**, when the user selects it. After that the user's
/// own settings win: [applyPreset] is never called again unless the user
/// explicitly re-selects a preset.
class PresetService {
  static const String _presetIdKey = 'persona_preset_id';
  static const String _presetAppliedKey = 'persona_preset_applied';
  static const String _frictionKey = 'friction';

  /// The id of the currently selected preset, or null if none was chosen.
  static Future<String?> activePresetId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_presetIdKey);
  }

  /// The currently selected preset, falling back to the first preset.
  static Future<PersonaPreset> activePreset() async {
    return presetById(await activePresetId());
  }

  /// The morning friction dial. Defaults to the active preset's friction.
  static Future<Friction> friction() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_frictionKey);
    if (stored != null) return Friction.fromStorage(stored);
    return (await activePreset()).friction;
  }

  /// Sets the friction dial independently of the persona.
  static Future<void> setFriction(Friction friction) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_frictionKey, friction.storageValue);
  }

  /// Writes the preset's defaults into the settings store.
  ///
  /// Existing user values are overwritten: this is an explicit user action
  /// (selecting a preset), not a silent refresh.
  static Future<void> applyPreset(PersonaPreset preset) async {
    final prefs = await SharedPreferences.getInstance();

    for (final entry in preset.defaults.entries) {
      final value = entry.value;
      if (value is bool) {
        await prefs.setBool(entry.key, value);
      } else if (value is int) {
        await prefs.setInt(entry.key, value);
      } else if (value is double) {
        await prefs.setDouble(entry.key, value);
      } else if (value is String) {
        await prefs.setString(entry.key, value);
      }
    }

    await prefs.setString(_presetIdKey, preset.id);
    await prefs.setString(_frictionKey, preset.friction.storageValue);
    await prefs.setBool(_presetAppliedKey, true);
  }

  /// Applies [preset] and pushes the result into the running services (#121).
  ///
  /// [applyPreset] only writes SharedPreferences. Onboarding and Settings both
  /// use this so the sleep-tracking service reloads its settings and the
  /// bedtime reminder is scheduled (or cancelled) immediately, instead of
  /// waiting for the next launch.
  static Future<void> applyAndRefresh(PersonaPreset preset) async {
    await applyPreset(preset);
    await refreshRunningServices();
  }

  /// Re-reads the sleep settings from prefs into any running service and
  /// syncs the bedtime reminder notification with them.
  static Future<void> refreshRunningServices() async {
    final service = SleepTrackingService.maybeInstance;
    late final bool reminderEnabled;
    late final TimeOfDay bedtime;

    if (service != null) {
      await service.reloadSettings();
      reminderEnabled = service.bedtimeReminderEnabled;
      bedtime = service.bedtime;
    } else {
      // No service yet (e.g. a pure unit test): honour the stored values.
      final prefs = await SharedPreferences.getInstance();
      reminderEnabled = prefs.getBool('bedtime_reminder') ?? false;
      bedtime = SleepTrackingService.bedtimeFromStored(
        hour: prefs.getInt('bedtime_hour'),
        minute: prefs.getInt('bedtime_minute'),
      );
    }

    try {
      if (reminderEnabled) {
        await NotificationService.scheduleBedtimeReminder(bedtime);
      } else {
        await NotificationService.cancelBedtimeReminder();
      }
    } catch (e) {
      // Preset settings must still apply if the notification plugin is
      // unavailable (e.g. a host without the platform channel).
      logError('Failed to sync bedtime reminder: $e');
    }
  }

  /// Setting keys a persona overwrites, labelled for the confirmation prompt
  /// shown before [applyPreset] (#118).
  static const Map<String, String> _settingLabels = {
    'bedtime_reminder': 'Bedtime reminder',
    'sleep_goal_hours': 'Sleep goal',
    'auto_sleep_tracking': 'Automatic sleep tracking',
    'full_tracking_enabled': 'Full tracking',
    'gentle_wake_enabled': 'Gentle wake',
    'gentle_wake_duration_seconds': 'Gentle wake duration',
    'smart_alarm_enabled': 'Smart alarm',
    'smart_alarm_window_minutes': 'Smart alarm window',
    'wake_up_check_enabled': 'Wake-up check',
    'wake_up_check_delay_minutes': 'Wake-up check delay',
    'backup_alarm_enabled': 'Backup alarm',
    'captcha_required': 'Mission to dismiss',
    'no_escape_enabled': 'Block escape',
    'max_snooze_count': 'Max snoozes',
  };

  /// One-line descriptions of the settings [preset] would overwrite right now,
  /// before anything is written. Empty when the user's settings already match.
  static Future<List<String>> changesFor(PersonaPreset preset) async {
    final prefs = await SharedPreferences.getInstance();
    final changes = <String>[];

    final hour = prefs.getInt('bedtime_hour');
    final minute = prefs.getInt('bedtime_minute');
    final newHour = preset.defaults['bedtime_hour'] as int?;
    final newMinute = preset.defaults['bedtime_minute'] as int?;
    if ((newHour != null || newMinute != null) &&
        (hour != newHour || minute != newMinute)) {
      String fmt(int? h, int? m) =>
          '${(h ?? 22).toString().padLeft(2, '0')}:${(m ?? 0).toString().padLeft(2, '0')}';
      changes.add('Bedtime: ${fmt(hour, minute)} → ${fmt(newHour ?? hour, newMinute ?? minute)}');
    }

    for (final entry in preset.defaults.entries) {
      final label = _settingLabels[entry.key];
      if (label == null) continue;
      final before = prefs.get(entry.key);
      if (before == entry.value) continue;
      changes.add('$label: ${_formatValue(entry.key, before)} → '
          '${_formatValue(entry.key, entry.value)}');
    }
    return changes;
  }

  static String _formatValue(String key, Object? value) {
    if (value == null) return 'Off';
    if (value is bool) return value ? 'On' : 'Off';
    if (key == 'sleep_goal_hours') return '$value h';
    if (key == 'gentle_wake_duration_seconds') return '$value s';
    if (key == 'smart_alarm_window_minutes' ||
        key == 'wake_up_check_delay_minutes') {
      return '$value min';
    }
    return '$value';
  }

  /// Whether a preset has ever been applied. Used to decide whether onboarding
  /// should ask the user to pick one.
  static Future<bool> isConfigured() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_presetAppliedKey) ?? false;
  }
}