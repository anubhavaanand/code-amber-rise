import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';

import 'log.dart';

/// Formats an uncaught error and its stack into one log line.
String describeUncaughtError(Object error, StackTrace? stack) =>
    stack == null ? '$error' : '$error\n$stack';

/// Installs app-wide handlers for errors outside the widget tree (#138).
///
/// Flutter framework errors and uncaught platform (zone) errors used to only
/// reach the console, or vanish in release. Both now go through [logError].
/// In debug, Flutter still gets its usual red-screen presentation.
void installGlobalErrorHandlers() {
  final presentError = FlutterError.presentError;
  FlutterError.onError = (details) {
    logError(
      'FlutterError: ${describeUncaughtError(details.exception, details.stack)}',
    );
    if (kDebugMode) {
      presentError(details);
    }
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    logError('Uncaught platform error: ${describeUncaughtError(error, stack)}');
    return true;
  };
}
