import 'package:flutter/foundation.dart';

/// Logs a message in debug builds only.
///
/// Goes through [debugPrint] rather than [print] so it stays lint-clean
/// (`avoid_print`), is throttled by the framework, and can be intercepted
/// in tests.
void logDebug(String message) {
  if (kDebugMode) {
    debugPrint('[rise] $message');
  }
}

/// Logs an error in every build, including release.
///
/// Used on paths that swallow an exception (e.g. a failed native alarm call):
/// gating those on [kDebugMode] would leave a release build with no logcat
/// trace when the OS alarm is left scheduled or ringing.
void logError(String message) {
  debugPrint('[rise] $message');
}