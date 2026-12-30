import 'dart:convert';

/// Clamps a mission difficulty to the valid 1..5 range.
///
/// Difficulty can arrive from a corrupt database row or a stale intent extra,
/// so every mission normalises it before using it in arithmetic or switches.
int clampMissionDifficulty(int difficulty) {
  if (difficulty < 1) return 1;
  if (difficulty > 5) return 5;
  return difficulty;
}

/// Clamps a progress value to the 0..1 range expected by progress indicators.
double clampMissionProgress(double value) {
  if (value.isNaN || value.isInfinite) return 0;
  if (value < 0) return 0;
  if (value > 1) return 1;
  return value;
}

/// Progress of [current] out of [target], safely clamped to 0..1.
double missionProgress(int current, int target) {
  if (target <= 0) return 0;
  return clampMissionProgress(current / target);
}

/// Reads a registered barcode from an alarm's `missionData` JSON blob.
///
/// Accepts either `barcode` or `registeredBarcode` keys. Returns null when the
/// field is missing, empty, or not valid JSON so callers can fall back to
/// registration mode instead of crashing.
String? barcodeFromMissionData(String? missionData) {
  if (missionData == null || missionData.trim().isEmpty) return null;
  try {
    final decoded = jsonDecode(missionData);
    if (decoded is! Map) return null;
    final value = decoded['registeredBarcode'] ?? decoded['barcode'];
    if (value is String && value.trim().isNotEmpty) return value;
  } catch (_) {
    // Ignore malformed mission config and treat it as unregistered.
  }
  return null;
}
