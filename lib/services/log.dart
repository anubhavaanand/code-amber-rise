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