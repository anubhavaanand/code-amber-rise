// Regression tests for the notification fixes:
// #24 — namespaced notification IDs and one cancel-all routine per alarm.
// #26 — alarm/snooze notification payloads route to the ring screen.
// #173 — a cold-start notification launch payload is kept until the router
//   registers, so the bedtime tap still opens tracking with autoStart.
// #174 — a background tap handler exists and records its payload.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
// ignore: depend_on_referenced_packages
import 'package:flutter_local_notifications_platform_interface/flutter_local_notifications_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rise/services/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('notification IDs (#24)', () {
    test('no collisions across representative alarm ids', () {
      final ids = <int>{};
      for (final alarmId in [0, 1, 2, 99, 100, 200, 999, 1234, 99999]) {
        ids.add(NotificationService.alarmNotificationId(alarmId));
        ids.add(NotificationService.snoozeNotificationId(alarmId));
        ids.add(NotificationService.wakeCheckNotificationId(alarmId));
      }
      ids.add(NotificationService.bedtimeReminderId);
      expect(ids.length,
          9 * 3 + 1, reason: 'every type+alarmId must map to a distinct id');

      // The old scheme collided: alarm 100's cascade (alarmId*100+i, starts
      // at 10000) matched alarm 0's wake check (alarmId + 10000).
      expect(NotificationService.wakeCheckNotificationId(0),
          isNot(NotificationService.alarmNotificationId(100)));
      // Alarm 200's snooze (alarmId + 20000) matched alarm 200's first
      // cascade entry (alarmId * 100).
      expect(NotificationService.snoozeNotificationId(200),
          isNot(NotificationService.alarmNotificationId(200)));
    });

    test('ids stay inside the declared namespaces', () {
      expect(NotificationService.alarmNotificationId(1), 1000001);
      expect(NotificationService.snoozeNotificationId(1), 2000001);
      expect(NotificationService.wakeCheckNotificationId(1), 3000001);
      expect(NotificationService.bedtimeReminderId, 9000000);
    });

    test('cancelAllForAlarm cancels alarm, snooze and wake-check ids',
        () async {
      // Run as Android so the plugin's Android implementation dispatches
      // cancel() over the dexterous MethodChannel, where the calls can be
      // recorded without a platform.
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      // Register the Android plugin implementation the way the plugin's
      // generated registrant does on a device.
      FlutterLocalNotificationsPlatform.instance =
          AndroidFlutterLocalNotificationsPlugin();
      // Android's plugin implementation answers cancel() on this channel.
      final cancelled = <int>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'),
        (call) async {
          if (call.method == 'cancel') {
            final args = call.arguments;
            cancelled.add(args is Map ? args['id'] as int : args as int);
          }
          return null;
        },
      );
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
                const MethodChannel('dexterous.com/flutter/local_notifications'),
                null);
      });

      await NotificationService.cancelAllForAlarm(7);
      expect(cancelled, containsAll(<int>[
        NotificationService.alarmNotificationId(7),
        NotificationService.snoozeNotificationId(7),
        NotificationService.wakeCheckNotificationId(7),
      ]));
      expect(cancelled.toSet().length, cancelled.length,
          reason: 'no id should be cancelled twice');
    });
  });

  group('payload routing (#26)', () {
    test('parses an alarm/snooze payload into ring arguments', () {
      expect(NotificationService.parseAlarmPayload('42|math|3'), {
        'alarmId': 42,
        'missionType': 'math',
        'difficulty': 3,
      });
      expect(NotificationService.parseAlarmPayload('bedtime_reminder'), isNull);
      expect(NotificationService.parseAlarmPayload('nope'), isNull);
      expect(NotificationService.parseAlarmPayload(null), isNull);
    });

    test('tapping a snooze notification routes to the alarm callback',
        () async {
      SharedPreferences.setMockInitialValues({});
      final routed = <Map<String, dynamic>>[];
      // A tap that arrives before the callback is registered is kept and
      // delivered once it registers (#173).
      NotificationService.handleNotificationPayload('5|math|2');
      NotificationService.setAlarmTapCallback(routed.add);
      expect(routed, [
        {'alarmId': 5, 'missionType': 'math', 'difficulty': 2},
      ]);
    });
  });

  group('background tap handler (#174)', () {
    test('records the tapped payload for the next launch', () async {
      SharedPreferences.setMockInitialValues({});
      notificationTapBackground(const NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotification,
        payload: 'bedtime_reminder',
      ));
      await Future<void>.delayed(Duration.zero);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('pending_notification_payload'), 'bedtime_reminder');
    });
  });
}
