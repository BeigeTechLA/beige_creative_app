import 'dart:async';

import 'package:beige_creative_app/core/notifications/push_notification_service.dart';
import 'package:beige_creative_app/core/notifications/push_token_sync_provider.dart';
import 'package:beige_creative_app/core/firebase/telemetry_client.dart';
import 'package:beige_creative_app/core/providers/auth_state_provider.dart';
import 'package:beige_creative_app/core/providers/core_providers.dart';
import 'package:beige_creative_app/core/session/session_store.dart';
import 'package:beige_creative_app/features/notification/domain/repositories/notification_repository.dart';
import 'package:beige_creative_app/features/notification/presentation/providers/notification_list_providers.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mocks.dart';

class _Messaging extends Mock implements FirebaseMessaging {}

class _Local extends Mock implements FlutterLocalNotificationsPlugin {}

class _Repo extends Mock implements NotificationRepository {}

class _Telemetry extends Mock implements TelemetryClient {}

class _Settings extends Fake implements NotificationSettings {
  @override
  AuthorizationStatus get authorizationStatus => AuthorizationStatus.authorized;
}

// ignore_for_file: deprecated_member_use
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Messaging messaging;
  late _Repo repo;
  late PushNotificationService service;
  late CompositeSessionStore session;
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    messaging = _Messaging();
    repo = _Repo();
    final telemetry = _Telemetry();
    when(
      () => telemetry.clearUserIdentity(
        emitLogoutEvent: any(named: 'emitLogoutEvent'),
      ),
    ).thenAnswer((_) async {});
    when(() => messaging.getToken()).thenAnswer((_) async => 'tok');
    when(() => messaging.deleteToken()).thenAnswer((_) async {});
    when(
      () => messaging.requestPermission(
        alert: any(named: 'alert'),
        badge: any(named: 'badge'),
        sound: any(named: 'sound'),
        provisional: any(named: 'provisional'),
        criticalAlert: any(named: 'criticalAlert'),
        announcement: any(named: 'announcement'),
      ),
    ).thenAnswer((_) async => _Settings());
    when(
      () => messaging.setForegroundNotificationPresentationOptions(
        alert: any(named: 'alert'),
        badge: any(named: 'badge'),
        sound: any(named: 'sound'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => repo.removeFcmToken(sessionId: any(named: 'sessionId')),
    ).thenAnswer((_) async {});
    service = PushNotificationService.forTesting(
      messaging: messaging,
      localNotifications: _Local(),
    );
    session = CompositeSessionStore(
      secure: FakeSecureSessionBackend(),
      prefs: FakePrefsSessionBackend(),
    );
    await session.writeToken('jwt');
    container = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(session),
        prefsProvider.overrideWithValue(await SharedPreferences.getInstance()),
        telemetryClientProvider.overrideWithValue(telemetry),
        notificationRepositoryProvider.overrideWithValue(repo),
        pushNotificationServiceProvider.overrideWithValue(service),
        authStateProvider.overrideWith(() => AuthStateNotifier(initial: true)),
      ],
    );
  });
  tearDown(() => container.dispose());

  for (final logoutFirst in [false, true]) {
    testWidgets('failed token POST, logout during wait: $logoutFirst', (
      tester,
    ) async {
      var calls = 0;
      when(
        () => repo.saveFcmToken(
          fcmToken: any(named: 'fcmToken'),
          sessionId: any(named: 'sessionId'),
        ),
      ).thenAnswer((_) async {
        if (calls++ == 0) throw StateError('network');
      });
      container.read(pushTokenSyncProvider);
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      expect(calls, 1);
      if (logoutFirst) {
        unawaited(container.read(authStateProvider.notifier).logout());
        await tester.pump();
      }
      await tester.pump(const Duration(seconds: 4));
      expect(calls, logoutFirst ? 1 : 2);
      await tester.pump(const Duration(seconds: 10));
    });
  }
}
