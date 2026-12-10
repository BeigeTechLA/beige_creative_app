import 'dart:async';

import 'package:beige_creative_app/core/notifications/push_notification_service.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Messaging extends Mock implements FirebaseMessaging {}

class _Local extends Mock implements FlutterLocalNotificationsPlugin {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final step in ['local notifications', 'token', 'launch capture']) {
    test('a failing $step step does not throw or drop later taps', () async {
      SharedPreferences.setMockInitialValues({});
      registerFallbackValue(const InitializationSettings());
      final messaging = _Messaging();
      final local = _Local();
      final opened = StreamController<RemoteMessage>();
      addTearDown(opened.close);

      when(
        () => local.initialize(
          settings: any(named: 'settings'),
          onDidReceiveNotificationResponse: any(
            named: 'onDidReceiveNotificationResponse',
          ),
          onDidReceiveBackgroundNotificationResponse: any(
            named: 'onDidReceiveBackgroundNotificationResponse',
          ),
        ),
      ).thenAnswer((_) async {
        if (step == 'local notifications') throw StateError(step);
        return true;
      });
      when(
        () => local.getNotificationAppLaunchDetails(),
      ).thenAnswer((_) async => null);
      // ignore: deprecated_member_use
      when(() => messaging.getToken()).thenAnswer((_) async => 'tok');
      // ignore: deprecated_member_use
      when(() => messaging.onTokenRefresh).thenAnswer((_) {
        if (step == 'token') throw StateError(step);
        return const Stream.empty();
      });
      when(() => messaging.getInitialMessage()).thenAnswer((_) async {
        if (step == 'launch capture') throw StateError(step);
        return null;
      });

      final service = PushNotificationService.forTesting(
        messaging: messaging,
        localNotifications: local,
        openedMessages: opened.stream,
      );
      await service.initialize();

      opened.add(const RemoteMessage(data: {'type': 'chat', 'chat_id': '42'}));
      await Future<void>.delayed(Duration.zero);
      expect(service.pendingPayload?.chatId, '42');
      verify(() => messaging.getInitialMessage()).called(1);
    });
  }
}
