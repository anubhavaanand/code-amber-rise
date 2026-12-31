import 'dart:async';

import 'package:flutter/widgets.dart';

import 'bootstrap.dart';
import 'services/error_reporting.dart';
import 'startup_gate.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  installGlobalErrorHandlers();

  // Show the shell on the first frame; bootstrap (Isar, services) runs inside
  // the gate so an alarm launch never waits on the database (#13).
  runApp(const RiseBootstrap());

  // Permission dialogs wait until the UI is up and never block Isar or the
  // ring screen (#13).
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(requestStartupPermissions());
  });
}
