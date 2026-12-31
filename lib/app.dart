import 'package:flutter/cupertino.dart'
    show CupertinoPageRoute, CupertinoPageScaffold, CupertinoTheme;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:isar/isar.dart';

import 'models/alarm.dart';
import 'screens/alarm_edit_screen.dart';
import 'screens/alarm_ring_screen.dart';
import 'screens/home_shell.dart';
import 'screens/nap_timer_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/sleep_history_screen.dart';
import 'services/log.dart';
import 'services/preset_service.dart';
import 'services/sleep_tracking_service.dart';
import 'theme/app_theme.dart';
import 'widgets/rise_ui.dart';

/// MethodChannel for receiving intents from native side
const MethodChannel _intentChannel = MethodChannel('com.rise.app.intent');

/// Global navigator key for routing from outside widget tree
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

/// A sensible default for a new alarm: the next occurrence of 07:00.
DateTime defaultNewAlarmTime(DateTime now) {
  final candidate = DateTime(now.year, now.month, now.day, 7);
  return candidate.isAfter(now)
      ? candidate
      : candidate.add(const Duration(days: 1));
}

class RiseApp extends StatefulWidget {
  final Isar isar;

  const RiseApp({super.key, required this.isar});

  @override
  State<RiseApp> createState() => _RiseAppState();
}

class _RiseAppState extends State<RiseApp> with WidgetsBindingObserver {
  Map<String, dynamic>? _pendingAlarmData;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setupIntentChannel();
    _checkInitialIntent();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // The service outlives the UI only while the app does; release its
    // stream, sensor subscriptions and timers with the root widget (#148).
    SleepTrackingService.disposeInstance();
    super.dispose();
  }

  /// Set up handler for incoming intents from native
  void _setupIntentChannel() {
    _intentChannel.setMethodCallHandler((call) async {
      if (call.method == 'launchAlarm') {
        // Validate the payload shape (#170). A null or non-map argument would
        // otherwise throw inside the handler, which tears down the channel and
        // breaks every later native-to-Dart alarm delivery for the session.
        final alarmData = _asAlarmData(call.arguments);
        if (alarmData != null) {
          _navigateToAlarmRing(alarmData);
        }
      }
    });
  }

  /// Check if app was launched with alarm intent
  Future<void> _checkInitialIntent() async {
    try {
      final result = await _intentChannel.invokeMethod('getInitialIntent');
      final alarmData = _asAlarmData(result);
      if (alarmData != null) {
        _pendingAlarmData = alarmData;
      }
    } catch (e) {
      // Channel not set up yet on native side, ignore
      logError('No initial intent available: $e');
    }
  }

  /// Coerces a raw platform argument into alarm data, or null when it is not a
  /// usable map. Never throws, so a malformed intent cannot break the channel.
  static Map<String, dynamic>? _asAlarmData(Object? arguments) {
    if (arguments is Map) {
      return arguments.cast<String, dynamic>();
    }
    if (arguments != null) {
      logError('Ignoring malformed alarm intent: ${arguments.runtimeType}');
    }
    return null;
  }

  /// Navigate to alarm ring screen with parameters
  void _navigateToAlarmRing(Map<String, dynamic> alarmData) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      navigatorKey.currentState?.pushNamed(
        '/alarm-ring',
        arguments: alarmData,
      );
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      SleepTrackingService.instance.onAppForeground();
      if (_pendingAlarmData != null) {
        _navigateToAlarmRing(_pendingAlarmData!);
        _pendingAlarmData = null;
      }
    } else if (state == AppLifecycleState.paused) {
      SleepTrackingService.instance.onAppBackground();
    } else if (state == AppLifecycleState.inactive) {
      // Re-check as soon as the app stops being interactive too (#220): the
      // bedtime window may have opened while the app was in the foreground.
      SleepTrackingService.instance.refreshAutoDetection();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rise',
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      builder: (context, child) => CupertinoTheme(
        data: buildRiseCupertinoTheme(),
        child: child ?? const SizedBox.shrink(),
      ),
      initialRoute: '/',
      onGenerateRoute: (settings) {
        // Check for pending alarm data on initial route
        if (settings.name == '/' && _pendingAlarmData != null) {
          final alarmData = _pendingAlarmData;
          _pendingAlarmData = null;
          return CupertinoPageRoute(
            settings: const RouteSettings(name: '/alarm-ring'),
            builder: (context) => AlarmRingScreen(initialData: alarmData),
          );
        }

        switch (settings.name) {
          case '/':
            return CupertinoPageRoute(
              builder: (context) => _RootGate(
                isar: widget.isar,
                onOnboardingDone: () {
                  navigatorKey.currentState
                      ?.pushReplacementNamed('/');
                },
              ),
            );
          case '/alarm-ring':
            final args = settings.arguments as Map<String, dynamic>?;
            return CupertinoPageRoute(
              settings: settings,
              fullscreenDialog: true,
              builder: (context) => AlarmRingScreen(initialData: args),
            );
          case '/alarm-new':
            return CupertinoPageRoute(
              settings: settings,
              builder: (context) => AlarmEditScreen(
                isar: widget.isar,
                alarm: Alarm.create(time: defaultNewAlarmTime(DateTime.now())),
                isNew: true,
              ),
            );
          case '/settings':
            return CupertinoPageRoute(
              settings: settings,
              builder: (context) => SettingsScreen(),
            );
          case '/nap':
            return CupertinoPageRoute(
              settings: settings,
              builder: (context) => NapTimerScreen(isar: widget.isar),
            );
          case '/sleep-history':
            return CupertinoPageRoute(
              settings: settings,
              builder: (context) => SleepHistoryScreen(isar: widget.isar),
            );
          default:
            return CupertinoPageRoute(
              builder: (context) => _RootGate(
                isar: widget.isar,
                onOnboardingDone: () {
                  navigatorKey.currentState
                      ?.pushReplacementNamed('/');
                },
              ),
            );
        }
      },
    );
  }
}

/// Decides whether to show onboarding or the app.
///
/// The check happens once per app start. Onboarding is only shown when no
/// preset has ever been applied, so a configured user is never asked again.
class _RootGate extends StatefulWidget {
  const _RootGate({required this.isar, required this.onOnboardingDone});

  final Isar isar;
  final VoidCallback onOnboardingDone;

  @override
  State<_RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<_RootGate> {
  Future<bool>? _configured;

  @override
  void initState() {
    super.initState();
    _configured = PresetService.isConfigured();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _configured,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const CupertinoPageScaffold(child: RiseLoading());
        }
        if (snapshot.data == true) {
          return HomeShell(isar: widget.isar);
        }
        return OnboardingScreen(onDone: widget.onOnboardingDone);
      },
    );
  }
}