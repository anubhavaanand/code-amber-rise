import 'package:flutter/material.dart';
import 'package:isar/isar.dart';

import 'app.dart';
import 'bootstrap.dart';
import 'services/log.dart';
import 'theme/app_theme.dart';
import 'widgets/rise_button.dart';
import 'widgets/rise_ui.dart';

/// Result of one bootstrap attempt; failures become data, not zone errors.
class _BootstrapResult {
  const _BootstrapResult.ok(this.isar) : error = null;
  const _BootstrapResult.failed(this.error) : isar = null;

  final Isar? isar;
  final Object? error;
}

/// Root widget shown immediately on launch (#13, #139).
///
/// Paints a minimal themed shell while [load] (normally [bootstrap]) runs in
/// the background. When it resolves the real [RiseApp] replaces the shell. If
/// the database cannot be opened, a recoverable error screen with a Retry
/// button is shown instead of crashing before the first frame.
class RiseBootstrap extends StatefulWidget {
  const RiseBootstrap({super.key, this.load});

  /// Overridable for tests; defaults to [bootstrap].
  final Future<Isar> Function()? load;

  @override
  State<RiseBootstrap> createState() => _RiseBootstrapState();
}

class _RiseBootstrapState extends State<RiseBootstrap> {
  late Future<_BootstrapResult> _future;

  @override
  void initState() {
    super.initState();
    _future = _attempt();
  }

  Future<_BootstrapResult> _attempt() async {
    try {
      return _BootstrapResult.ok(await (widget.load ?? bootstrap)());
    } catch (e) {
      logError('Startup failed: $e');
      return _BootstrapResult.failed(e);
    }
  }

  void _retry() {
    setState(() {
      _future = _attempt();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_BootstrapResult>(
      future: _future,
      builder: (context, snapshot) {
        final result = snapshot.data;
        if (snapshot.connectionState != ConnectionState.done) {
          return const _StartupShell();
        }
        if (result == null || result.isar == null) {
          return _StartupErrorApp(error: result?.error, onRetry: _retry);
        }
        return RiseApp(isar: result.isar!);
      },
    );
  }
}

/// Minimal dark shell painted before the real app is ready.
class _StartupShell extends StatelessWidget {
  const _StartupShell();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rise',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(child: RiseLoading()),
      ),
    );
  }
}

/// Recoverable screen shown when bootstrap fails (e.g. Isar.open threw).
class _StartupErrorApp extends StatelessWidget {
  const _StartupErrorApp({required this.error, required this.onRetry});

  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rise',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline,
                    color: AppColors.onSurfaceVariant,
                    size: 40,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    "Rise couldn't start",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.onSurface,
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Your alarms are safe on this device. '
                    'Something went wrong loading app data:\n$error',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.onSurfaceVariant,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 24),
                  RiseButton.primary(
                    key: const Key('startup-retry'),
                    label: 'Retry',
                    onPressed: onRetry,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
