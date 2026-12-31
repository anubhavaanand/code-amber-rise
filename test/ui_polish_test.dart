// Regression tests for the UI polish issues:
//   #118 persona change confirmation
//   #125 night clock wakelock
//   #134 shared EmptyState
//   #136 lazy HomeShell tabs
//   #175 debounced settings search

import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:rise/models/alarm.dart';
import 'package:rise/models/sleep_record.dart';
import 'package:rise/screens/home_shell.dart';
import 'package:rise/screens/night_clock_screen.dart';
import 'package:rise/screens/settings_screen.dart';
import 'package:rise/screens/sleep_tab.dart';
import 'package:rise/services/preset_service.dart';
import 'package:rise/services/sleep_tracking_service.dart';
import 'package:rise/widgets/empty_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

String? _isarLib() {
  final env = Platform.environment['ISAR_LIB'];
  if (env != null && File(env).existsSync()) return env;
  final home = Platform.environment['HOME'];
  if (home == null) return null;
  final hosted = Directory('$home/.pub-cache/hosted/pub.dev');
  if (!hosted.existsSync()) return null;
  for (final e in hosted.listSync()) {
    if (e is Directory && e.path.contains('isar_flutter_libs-')) {
      final lib = File('${e.path}/linux/libisar.so');
      if (lib.existsSync()) return lib.path;
    }
  }
  return null;
}

var _dbSeq = 0;

Future<Isar> _openIsar(WidgetTester tester, String name) async {
  final lib = _isarLib();
  if (lib != null) {
    Isar.initializeIsarCore(libraries: {Abi.linuxX64: lib});
  }
  final tempDir = Directory.systemTemp.createTempSync('rise_ui_polish');
  final isar = (await tester.runAsync(
    () => Isar.open(
      [AlarmSchema, SleepRecordSchema],
      directory: tempDir.path,
      name: '${name}_${_dbSeq++}',
    ),
  ))!;
  // Don't close/delete here: an in-flight Isar call from a widget disposed
  // with the test would block the binding. Temp dir is under /tmp.
  addTearDown(() {
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });
  return isar;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('#134 EmptyState', () {
    testWidgets('renders icon, title and subtitle consistently',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: EmptyState(
            icon: Icons.insights_outlined,
            title: 'Nothing to score yet',
            subtitle: 'Track a few nights.',
          ),
        ),
      ));
      expect(find.byIcon(Icons.insights_outlined), findsOneWidget);
      expect(find.text('Nothing to score yet'), findsOneWidget);
      expect(find.text('Track a few nights.'), findsOneWidget);
    });
  });

  group('#125 night clock wakelock', () {
    testWidgets('holds a wakelock while visible and releases it on dispose',
        (tester) async {
      final calls = <Object?>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(nightClockWakelockChannel,
              (call) async {
        calls.add('${call.method}:${call.arguments}');
        return true;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(nightClockWakelockChannel, null);
      });

      await tester.pumpWidget(const MaterialApp(home: NightClockScreen()));
      await tester.pump();
      expect(calls, contains('keepScreenOn:true'));

      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pump();
      expect(calls, contains('keepScreenOn:false'));
    });
  });

  group('#136 lazy HomeShell tabs', () {
    testWidgets('does not build off-screen tabs until first visited',
        (tester) async {
      final isar = await _openIsar(tester, 'rise_lazy_tabs');
      await tester.pumpWidget(MaterialApp(home: HomeShell(isar: isar)));
      await tester.pump();

      expect(find.byType(SleepTab), findsNothing,
          reason: 'the Sleep tab must not be built at startup');
      expect(find.text('Sleep'), findsOneWidget); // tab bar label only

      await tester.tap(find.text('Sleep'));
      await tester.pump();
      expect(find.byType(SleepTab), findsOneWidget,
          reason: 'the Sleep tab is built on first visit');
    });
  });

  group('#118/#175 settings', () {
    late Isar isar;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
    });

    Future<void> pumpSettings(WidgetTester tester) async {
      isar = await _openIsar(tester, 'rise_settings');
      await tester.runAsync(() => SleepTrackingService.initialize(isar));
      addTearDown(() => SleepTrackingService.maybeInstance?.dispose());
      await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
      // _load() awaits SharedPreferences; let it settle.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      expect(find.text('Settings'), findsOneWidget);
    }

    testWidgets('search waits for the debounce before filtering (#175)',
        (tester) async {
      await pumpSettings(tester);

      await tester.enterText(
          find.byType(CupertinoSearchTextField), 'bedtime');
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Persona'), findsOneWidget,
          reason: 'no filtering before the debounce elapses');

      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Persona'), findsNothing,
          reason: 'the debounced query filters the groups');
      expect(find.text('Bedtime'), findsOneWidget);
    });

    Future<void> openPersonaConfirm(WidgetTester tester) async {
      await pumpSettings(tester);
      await tester.tap(find.text('Persona'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('9-to-6 worker'));
      await tester.pumpAndSettle();
      expect(find.text('Switch to 9-to-6 worker?'), findsOneWidget,
          reason: 'a confirmation must list the changes before applying');
    }

    testWidgets('cancelling the persona confirmation leaves settings alone (#118)',
        (tester) async {
      await openPersonaConfirm(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await PresetService.isConfigured(), isFalse,
          reason: 'cancelling must not apply the persona');
      expect(await PresetService.activePresetId(), isNull);
    });

    testWidgets('confirming the persona applies its defaults (#118)',
        (tester) async {
      await openPersonaConfirm(tester);
      await tester.tap(find.text('Apply defaults'));
      await tester.pumpAndSettle();
      expect(await PresetService.isConfigured(), isTrue);
      expect(await PresetService.activePresetId(), 'worker');
    });
  });
}
