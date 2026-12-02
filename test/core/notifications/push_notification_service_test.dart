import 'dart:async';
import 'dart:convert';

import 'package:beige_creative_app/core/notifications/push_notification_service.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:beige_creative_app/app/routes.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Messaging extends Mock implements FirebaseMessaging {}

class _Local extends Mock implements FlutterLocalNotificationsPlugin {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Messaging messaging;
  late _Local local;
  late PushNotificationService service;
  late StreamController<RemoteMessage> foreground;
  late StreamController<RemoteMessage> opened;
  late void Function(NotificationResponse) tap;
  late void Function(NotificationResponse) backgroundTap;

  const data = {
    'type': 'chat',
    'chat_id': 'room-42',
    'title': 'Alex',
    'body': 'Hello',
  };
  const remote = RemoteMessage(data: data);

  setUpAll(() {
    registerFallbackValue(const InitializationSettings());
    registerFallbackValue(const NotificationDetails());
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    messaging = _Messaging();
    local = _Local();
    foreground = StreamController<RemoteMessage>();
    opened = StreamController<RemoteMessage>();
    when(() => messaging.getInitialMessage()).thenAnswer((_) async => null);
    // ignore: deprecated_member_use
    when(() => messaging.getToken()).thenAnswer((_) async => 'test-token');
    when(
      // ignore: deprecated_member_use
      () => messaging.onTokenRefresh,
    ).thenAnswer((_) => const Stream.empty());
    when(
      () => local.getNotificationAppLaunchDetails(),
    ).thenAnswer((_) async => null);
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
    ).thenAnswer((invocation) async {
      tap =
          invocation.namedArguments[#onDidReceiveNotificationResponse]
              as void Function(NotificationResponse);
      backgroundTap =
          invocation.namedArguments[#onDidReceiveBackgroundNotificationResponse]
              as void Function(NotificationResponse);
      return true;
    });
    when(
      () => local.show(
        id: any(named: 'id'),
        title: any(named: 'title'),
        body: any(named: 'body'),
        notificationDetails: any(named: 'notificationDetails'),
        payload: any(named: 'payload'),
      ),
    ).thenAnswer((_) async {});
    service = PushNotificationService.forTesting(
      messaging: messaging,
      localNotifications: local,
      foregroundMessages: foreground.stream,
      openedMessages: opened.stream,
    );
  });
  tearDown(() async {
    service.tapRouter.detach();
    await foreground.close();
    await opened.close();
  });

  for (final source in [
    'foreground local tap',
    'background FCM open',
    'terminated FCM',
    'terminated local',
    'persisted tap',
  ]) {
    testWidgets('$source reaches visible chat after readiness', (tester) async {
      var ready = false;
      final router = GoRouter(
        initialLocation: Routes.home.path,
        routes: [
          GoRoute(
            path: Routes.home.path,
            name: Routes.home.name,
            builder: (_, _) => const Scaffold(body: Text('Home')),
          ),
          GoRoute(
            path: Routes.chat.path,
            name: Routes.chat.name,
            builder: (_, state) => Scaffold(
              body: Text(
                'Conversation ${(state.extra as Map)['conversationId']}',
              ),
            ),
          ),
        ],
      );
      addTearDown(() {
        service.tapRouter.detach();
        router.dispose();
      });
      service.tapRouter.attach(router, canNavigate: () => ready);
      if (source == 'terminated FCM') {
        when(
          () => messaging.getInitialMessage(),
        ).thenAnswer((_) async => remote);
      } else if (source == 'terminated local') {
        when(() => local.getNotificationAppLaunchDetails()).thenAnswer(
          (_) async => NotificationAppLaunchDetails(
            true,
            notificationResponse: NotificationResponse(
              notificationResponseType:
                  NotificationResponseType.selectedNotification,
              payload: jsonEncode(data),
            ),
          ),
        );
      } else if (source == 'persisted tap') {
        SharedPreferences.setMockInitialValues({
          PushNotificationService.pendingTapPrefsKey: jsonEncode(data),
        });
      }
      await service.initialize();
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      if (source == 'foreground local tap') {
        foreground.add(remote);
        await tester.pump();
        expect(service.pendingPayload, isNull);
        tap(
          NotificationResponse(
            notificationResponseType:
                NotificationResponseType.selectedNotification,
            payload: jsonEncode(data),
          ),
        );
      } else if (source == 'background FCM open') {
        opened.add(remote);
      }
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
      expect(service.pendingPayload?.chatId, 'room-42');
      ready = true;
      service.processPendingNotification();
      await tester.pumpAndSettle();
      expect(find.text('Conversation room-42'), findsOneWidget);
      expect(service.pendingPayload, isNull);
      service.processPendingNotification();
      await tester.pumpAndSettle();
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
      expect(router.canPop(), isFalse);
    });
  }

  test('ordinary launch does not invent a pending tap', () async {
    await service.initialize();
    expect(service.pendingPayload, isNull);
  });

  test('terminated FCM launch takes precedence over persisted tap', () async {
    SharedPreferences.setMockInitialValues({
      PushNotificationService.pendingTapPrefsKey:
          '{"type":"booking","booking_id":"9"}',
    });
    when(() => messaging.getInitialMessage()).thenAnswer((_) async => remote);
    await service.initialize();
    expect(service.pendingPayload?.chatId, 'room-42');
    expect(
      (await SharedPreferences.getInstance()).containsKey(
        PushNotificationService.pendingTapPrefsKey,
      ),
      isFalse,
    );
    verifyNever(() => local.getNotificationAppLaunchDetails());
  });

  test('terminated data-only local launch restores the payload', () async {
    when(() => local.getNotificationAppLaunchDetails()).thenAnswer(
      (_) async => NotificationAppLaunchDetails(
        true,
        notificationResponse: NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: jsonEncode(data),
        ),
      ),
    );
    await service.initialize();
    expect(service.pendingPayload?.chatId, 'room-42');
  });

  test('persisted background tap is recovered and removed', () async {
    SharedPreferences.setMockInitialValues({
      PushNotificationService.pendingTapPrefsKey: jsonEncode(data),
    });
    await service.initialize();
    expect(service.pendingPayload?.chatId, 'room-42');
    expect(
      (await SharedPreferences.getInstance()).containsKey(
        PushNotificationService.pendingTapPrefsKey,
      ),
      isFalse,
    );
  });

  for (final invalid in ['broken JSON', '[]', 'null']) {
    test('invalid persisted payload $invalid does not crash launch', () async {
      SharedPreferences.setMockInitialValues({
        PushNotificationService.pendingTapPrefsKey: invalid,
      });
      await service.initialize();
      expect(service.pendingPayload, isNull);
    });
    test('invalid local tap $invalid does not route', () async {
      await service.initialize();
      tap(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: invalid,
        ),
      );
      expect(service.pendingPayload, isNull);
    });
  }

  test(
    'background FCM open captures target without showing another notification',
    () async {
      await service.initialize();
      opened.add(remote);
      await Future<void>.delayed(Duration.zero);
      expect(service.pendingPayload?.chatId, 'room-42');
      verifyNever(
        () => local.show(
          id: any(named: 'id'),
          title: any(named: 'title'),
          body: any(named: 'body'),
          notificationDetails: any(named: 'notificationDetails'),
          payload: any(named: 'payload'),
        ),
      );
    },
  );

  for (final entry in {
    'chat': 'beige_chat_channel',
    'booking': 'beige_booking_channel',
    'meeting': 'beige_meeting_channel',
    'files': 'beige_general_channel',
    'profile': 'beige_general_channel',
    'unknown': 'beige_general_channel',
  }.entries) {
    test(
      'foreground ${entry.key} shows correct channel and routes only on tap',
      () async {
        await service.initialize();
        final message = RemoteMessage(
          data: {'title': 'Alex', 'body': 'Hello', 'type': entry.key},
        );
        foreground.add(message);
        await Future<void>.delayed(Duration.zero);
        expect(service.pendingPayload, isNull);
        final details =
            verify(
                  () => local.show(
                    id: any(named: 'id'),
                    title: 'Alex',
                    body: 'Hello',
                    notificationDetails: captureAny(
                      named: 'notificationDetails',
                    ),
                    payload: jsonEncode(message.data),
                  ),
                ).captured.single
                as NotificationDetails;
        expect(details.android?.channelId, entry.value);
        tap(
          NotificationResponse(
            notificationResponseType:
                NotificationResponseType.selectedNotification,
            payload: jsonEncode(message.data),
          ),
        );
        expect(service.pendingPayload?.rawMap, message.data);
        expect(service.pendingPayload?.type.name, entry.key);
      },
    );
  }

  test(
    'background local tap callback persists payload for next launch',
    () async {
      await service.initialize();
      backgroundTap(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: jsonEncode(data),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        (await SharedPreferences.getInstance()).getString(
          PushNotificationService.pendingTapPrefsKey,
        ),
        jsonEncode(data),
      );
      expect(service.pendingPayload, isNull);
    },
  );

  test(
    'initialization is idempotent and registers only one listener',
    () async {
      await service.initialize();
      await service.initialize();
      verify(() => messaging.getInitialMessage()).called(1);
      opened.add(remote);
      await Future<void>.delayed(Duration.zero);
      expect(service.pendingPayload?.chatId, 'room-42');
    },
  );
}
