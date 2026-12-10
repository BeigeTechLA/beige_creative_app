import 'package:beige_creative_app/config/env.dart';
import 'package:beige_creative_app/core/notifications/push_notification_service.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:beige_creative_app/features/home/presentation/widgets/home_welcome_header.dart';
import 'package:beige_creative_app/features/notification/data/models/notification_dto.dart';
import 'package:beige_creative_app/features/notification/data/repositories/notification_repository_impl.dart';
import 'package:beige_creative_app/features/notification/data/sources/notification_remote_source.dart';
import 'package:beige_creative_app/features/notification/domain/models/notification_counts.dart';
import 'package:beige_creative_app/features/notification/domain/models/notification_item.dart';
import 'package:beige_creative_app/features/notification/domain/models/notification_page.dart';
import 'package:beige_creative_app/features/notification/domain/repositories/notification_repository.dart';
import 'package:beige_creative_app/features/notification/presentation/providers/notification_list_providers.dart';
import 'package:beige_creative_app/features/notification/presentation/screens/notification_screen.dart';
import 'package:beige_creative_app/features/notification/presentation/screens/notification_section_screen.dart';
import 'package:beige_creative_app/features/notification/presentation/widgets/empty_notification_widget.dart';
import 'package:beige_creative_app/features/notification/presentation/widgets/notification_item_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _RemoteSourceMock extends Mock implements NotificationRemoteSource {}

class _MessagingMock extends Mock implements FirebaseMessaging {}

class _LocalNotificationsMock extends Mock
    implements FlutterLocalNotificationsPlugin {}

class _NotificationRepositoryFake implements NotificationRepository {
  _NotificationRepositoryFake({List<NotificationItem>? items})
    : items = items ?? _fixtures();

  final List<NotificationItem> items;
  final requests =
      <
        ({
          int page,
          int limit,
          String? status,
          String? search,
          String? category,
        })
      >[];
  bool failListRequests = false;
  int detailCalls = 0;

  @override
  Future<NotificationPage> getNotifications({
    int page = 1,
    int limit = 20,
    String? status,
    String? search,
    String? category,
  }) async {
    requests.add((
      page: page,
      limit: limit,
      status: status,
      search: search,
      category: category,
    ));
    if (failListRequests) throw StateError('notification list failed');
    var result = items.where((item) {
      if (status == 'read' && !item.isRead) {
        return false;
      }
      if (status == 'unread' && item.isRead) {
        return false;
      }
      if (category != null && item.category?.toLowerCase() != category) {
        return false;
      }
      if (search != null &&
          !'${item.title} ${item.message}'.toLowerCase().contains(
            search.toLowerCase(),
          )) {
        return false;
      }
      return true;
    }).toList();
    final start = (page - 1) * limit;
    result = start >= result.length
        ? <NotificationItem>[]
        : result.skip(start).take(limit).toList();
    // Mirrors a server that omits pagination metadata.
    return NotificationPage(items: result, currentPage: page, pageSize: limit);
  }

  @override
  Future<NotificationCounts> getNotificationCounts() async =>
      NotificationCounts(
        all: items.length,
        unread: items.where((item) => !item.isRead).length,
        shoots: items.where((item) => item.category == 'shoots').length,
        messages: items.where((item) => item.category == 'messages').length,
        meetings: items.where((item) => item.category == 'meetings').length,
      );

  @override
  Future<NotificationItem> getNotificationDetails(String id) async {
    detailCalls++;
    return items.firstWhere((item) => item.id == id);
  }

  int markAsReadCalls = 0;
  bool failMutations = false;

  @override
  Future<void> markAsRead(String id) async {
    markAsReadCalls++;
    if (failMutations) throw StateError('mark read failed');
    _setRead(id, true);
  }

  @override
  Future<void> markAsUnread(String id) async => _setRead(id, false);

  void _setRead(String id, bool value) {
    final index = items.indexWhere((item) => item.id == id);
    if (index >= 0) items[index] = items[index].copyWith(isRead: value);
  }

  @override
  Future<void> markAllAsRead() async {
    for (var i = 0; i < items.length; i++) {
      items[i] = items[i].copyWith(isRead: true);
    }
  }

  @override
  Future<void> deleteNotification(String id) async {
    items.removeWhere((item) => item.id == id);
  }

  @override
  Future<void> saveFcmToken({
    required String fcmToken,
    required String sessionId,
  }) async {}

  @override
  Future<void> removeFcmToken({required String sessionId}) async {}
}

List<NotificationItem> _fixtures() => [
  NotificationItem(
    id: 'unread-shoot',
    title: 'Shoot update',
    message: 'Lens ready',
    createdAt: DateTime.now(),
    category: 'shoots',
  ),
  NotificationItem(
    id: 'read-message',
    title: 'Message update',
    message: 'Lens delivered',
    createdAt: DateTime.now().subtract(const Duration(days: 1)),
    isRead: true,
    category: 'messages',
    payload: {'chat_room_id': 'room-123'},
  ),
  NotificationItem(
    id: 'unread-meeting',
    title: 'Meeting update',
    message: 'Call at 3',
    createdAt: DateTime.now().subtract(const Duration(days: 3)),
    category: 'meetings',
  ),
];

void main() {
  setUpAll(() => Env.init(Environment.dev));

  test(
    'repository gets unread total from the list API when counts omit it',
    () async {
      final source = _RemoteSourceMock();
      when(() => source.getNotificationCounts()).thenAnswer(
        (_) async => {
          'data': {'shoots': 12, 'messages': 59, 'meetings': 1},
        },
      );
      when(
        () => source.getNotifications(
          page: 1,
          limit: 20,
          status: 'unread',
          search: null,
          category: null,
        ),
      ).thenAnswer(
        (_) async => {
          'data': [
            {
              'id': 'a',
              'title': 'Unread',
              'message': 'Notice',
              'is_read': false,
            },
          ],
          'pagination': {'total': 2},
        },
      );

      final counts = await NotificationRepositoryImpl(
        source,
      ).getNotificationCounts();

      expect(counts.unread, 2);
      expect(counts.shoots, 12);
      verify(
        () => source.getNotifications(
          page: 1,
          limit: 20,
          status: 'unread',
          search: null,
          category: null,
        ),
      ).called(1);
    },
  );

  test(
    'repository forwards list filters and maps details and mutations',
    () async {
      final source = _RemoteSourceMock();
      when(
        () => source.getNotifications(
          page: 2,
          limit: 20,
          status: 'unread',
          search: 'lens',
          category: 'shoots',
        ),
      ).thenAnswer(
        (_) async => {
          'data': [
            {
              'id': 'a',
              'title': 'Shoot',
              'message': 'Lens',
              'category': 'shoots',
              'is_read': false,
            },
          ],
        },
      );
      when(() => source.getNotificationDetails('a')).thenAnswer(
        (_) async => {
          'data': {
            'id': 'a',
            'title': 'Details',
            'message': 'Complete',
            'is_read': false,
          },
        },
      );
      when(() => source.markAsRead('a')).thenAnswer((_) async {});
      when(() => source.markAsUnread('a')).thenAnswer((_) async {});
      when(() => source.deleteNotification('a')).thenAnswer((_) async {});

      final repository = NotificationRepositoryImpl(source);
      final list = await repository.getNotifications(
        page: 2,
        limit: 20,
        status: 'unread',
        search: 'lens',
        category: 'shoots',
      );
      final details = await repository.getNotificationDetails('a');
      await repository.markAsRead('a');
      await repository.markAsUnread('a');
      await repository.deleteNotification('a');

      expect(list.items.single.id, 'a');
      expect(details.title, 'Details');
      verify(
        () => source.getNotifications(
          page: 2,
          limit: 20,
          status: 'unread',
          search: 'lens',
          category: 'shoots',
        ),
      ).called(1);
      verify(() => source.markAsRead('a')).called(1);
      verify(() => source.markAsUnread('a')).called(1);
      verify(() => source.deleteNotification('a')).called(1);
    },
  );

  test(
    'provider preserves search across tabs and applies read filtering',
    () async {
      final repository = _NotificationRepositoryFake();
      final container = ProviderContainer(
        overrides: [
          notificationRepositoryProvider.overrideWithValue(repository),
        ],
      );
      final subscription = container.listen(
        notificationListProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      addTearDown(container.dispose);

      await Future<void>.delayed(Duration.zero);
      expect(repository.requests.first.status, 'unread');
      container.read(notificationListProvider.notifier).setSearchQuery('lens');
      await Future<void>.delayed(const Duration(milliseconds: 550));
      expect(repository.requests.last.status, 'unread');
      expect(repository.requests.last.search, 'lens');
      expect(
        container
            .read(notificationListProvider)
            .filteredNotifications
            .every((item) => !item.isRead),
        isTrue,
      );

      container
          .read(notificationListProvider.notifier)
          .selectTab(NotificationTab.Read);
      await Future<void>.delayed(Duration.zero);
      final state = container.read(notificationListProvider);
      expect(state.searchQuery, 'lens');
      expect(repository.requests.last.status, 'read');
      expect(state.filteredNotifications.map((item) => item.id), [
        'read-message',
      ]);
    },
  );

  test(
    'category filters map all seven categories to lowercase API values',
    () async {
      final repository = _NotificationRepositoryFake();
      final container = ProviderContainer(
        overrides: [
          notificationRepositoryProvider.overrideWithValue(repository),
        ],
      );
      final subscription = container.listen(
        notificationListProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      addTearDown(container.dispose);
      await Future<void>.delayed(Duration.zero);

      for (final category in [
        'Mentions',
        'Payments',
        'Projects',
        'Files',
        'Shoots',
        'Messages',
        'Meetings',
      ]) {
        container
            .read(notificationListProvider.notifier)
            .applyCategoryFilter(category);
        await Future<void>.delayed(Duration.zero);
        expect(repository.requests.last.category, category.toLowerCase());
        expect(repository.requests.last.status, 'unread');
      }
    },
  );

  test(
    'provider loads pages and supports read, unread, details, and delete',
    () async {
      final items = List.generate(
        25,
        (index) => NotificationItem(
          id: 'item-$index',
          title: 'Notice $index',
          message: 'Body',
          createdAt: DateTime.now(),
          isRead: false,
          category: 'shoots',
        ),
      );
      final repository = _NotificationRepositoryFake(items: items);
      final container = ProviderContainer(
        overrides: [
          notificationRepositoryProvider.overrideWithValue(repository),
        ],
      );
      final subscription = container.listen(
        notificationListProvider,
        (_, _) {},
      );
      final countsSubscription = container.listen(
        notificationCountProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      addTearDown(countsSubscription.close);
      addTearDown(container.dispose);
      await Future<void>.delayed(Duration.zero);
      final notifier = container.read(notificationListProvider.notifier);

      expect(
        container.read(notificationListProvider).notifications,
        hasLength(20),
      );
      await notifier.loadMore();
      expect(repository.requests.last.page, 2);
      expect(repository.requests.last.limit, 20);
      expect(
        container.read(notificationListProvider).notifications,
        hasLength(25),
      );

      await notifier.markAsRead('item-1');
      expect(
        container
            .read(notificationListProvider)
            .notifications
            .firstWhere((item) => item.id == 'item-1')
            .isRead,
        isTrue,
      );
      await container.read(notificationCountProvider.future);
      expect(container.read(notificationCountProvider).value?.unread, 24);
      notifier.selectTab(NotificationTab.Read);
      await Future<void>.delayed(Duration.zero);
      await notifier.markAsUnread('item-1');
      expect(
        container
            .read(notificationListProvider)
            .notifications
            .firstWhere((item) => item.id == 'item-1')
            .isRead,
        isFalse,
      );
      await container.read(notificationCountProvider.future);
      expect(container.read(notificationCountProvider).value?.unread, 25);
      expect((await notifier.getNotificationDetails('item-1'))?.id, 'item-1');
      await notifier.deleteNotification('item-1');
      expect(
        container
            .read(notificationListProvider)
            .notifications
            .any((item) => item.id == 'item-1'),
        isFalse,
      );
    },
  );

  testWidgets('Home bell reflects unread count from API provider', (
    tester,
  ) async {
    final items = _fixtures();
    items[1] = items[1].copyWith(isRead: false);
    final repository = _NotificationRepositoryFake(items: items);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: HomeWelcomeHeader(
              firstName: 'CP',
              profileImageUrl: '',
              onAvatarTap: _noop,
              onNotificationTap: _noop,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-unread-dot')), findsOneWidget);
  });

  testWidgets('notification screen shows retry instead of empty on API error', (
    tester,
  ) async {
    final repository = _NotificationRepositoryFake()..failListRequests = true;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(home: NotificationScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('No Notifications Yet'), findsNothing);

    repository.failListRequests = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Shoot update'), findsOneWidget);
  });

  testWidgets('Yesterday section contains only the previous calendar day', (
    tester,
  ) async {
    final items = _fixtures();
    items[1] = items[1].copyWith(isRead: false);
    final repository = _NotificationRepositoryFake(items: items);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp(
          home: NotificationSectionScreen(
            args: const NotificationSectionScreenArgs(
              sectionTitle: 'Yesterday',
              isTodaySection: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Lens delivered'), findsOneWidget);
    expect(find.text('Call at 3'), findsNothing);
  });

  testWidgets('notification card opens message without an overflow menu', (
    tester,
  ) async {
    var detailsOpened = 0;
    final item = NotificationItem(
      id: 'read-item',
      title: 'Message update',
      message: 'A message arrived',
      createdAt: DateTime.now(),
      isRead: true,
      category: 'messages',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NotificationItemCard(
            item: item,
            onActionTap: () => detailsOpened++,
          ),
        ),
      ),
    );
    await tester.tap(find.text('View Message Details'));
    expect(detailsOpened, 1);

    expect(find.byTooltip('Notification actions'), findsNothing);
  });

  testWidgets('empty notification widget uses CP copy', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: EmptyNotificationWidget())),
    );
    expect(find.text('No Notifications Yet'), findsOneWidget);
    expect(find.textContaining('creating a booking'), findsNothing);
    // Internal "CP" jargon must not reach users.
    expect(find.textContaining('CP'), findsNothing);
  });

  group('pagination parsing', () {
    Map<String, dynamic> item(String id) => {
      'id': id,
      'title': 'T $id',
      'message': 'M',
    };

    test('reads top-level pagination block', () {
      final dto = NotificationListResponseDto.fromJson({
        'data': [item('a'), item('b')],
        'pagination': {
          'total': '45',
          'current_page': 2,
          'per_page': 20,
          'last_page': 3,
        },
      });
      expect(dto.totalCount, 45);
      expect(dto.currentPage, 2);
      expect(dto.pageSize, 20);
      expect(dto.totalPages, 3);
    });

    test('reads data.meta.pagination with nested items', () {
      final dto = NotificationListResponseDto.fromJson({
        'data': {
          'items': [item('a')],
          'meta': {
            'pagination': {'totalCount': 7, 'currentPage': 1, 'hasMore': true},
          },
        },
      });
      expect(dto.data.single.id, 'a');
      expect(dto.totalCount, 7);
      expect(dto.hasMore, isTrue);
    });

    test('has_more string and next_page_url drive hasMore', () {
      expect(
        NotificationListResponseDto.fromJson({
          'data': [item('a')],
          'meta': {'has_more': 'false'},
        }).hasMore,
        isFalse,
      );
      expect(
        NotificationListResponseDto.fromJson({
          'data': [item('a')],
          'meta': {'next_page_url': null},
        }).hasMore,
        isFalse,
      );
      expect(
        NotificationListResponseDto.fromJson({
          'data': [item('a')],
          'meta': {'next_page_url': '/app-notifications?page=2'},
        }).hasMore,
        isTrue,
      );
    });

    test('no metadata falls back to requested page and list length', () {
      final dto = NotificationListResponseDto.fromJson({
        'data': [item('a')],
      }, requestedPage: 3);
      expect(dto.currentPage, 3);
      expect(dto.totalCount, 1);
      expect(dto.hasMore, isNull);
      expect(dto.pageSize, isNull);
    });

    test('drops items with an empty id and duplicate ids', () {
      final dto = NotificationListResponseDto.fromJson({
        'data': [
          item('a'),
          {'title': 'No id', 'message': 'M'},
          item('a'),
          item('b'),
        ],
      });
      expect(dto.data.map((e) => e.id), ['a', 'b']);
    });

    NotificationPage page(int count, {bool? hasMore}) => NotificationPage(
      items: List.generate(
        count,
        (i) => NotificationItem(
          id: '$i',
          title: 't',
          message: 'm',
          createdAt: DateTime(2026),
        ),
      ),
      currentPage: 1,
      pageSize: 20,
      hasMore: hasMore,
    );

    test('canLoadMore without metadata stops on a short page', () {
      expect(page(20).canLoadMore(loadedCount: 20), isTrue);
      expect(page(5).canLoadMore(loadedCount: 5), isFalse);
      expect(page(0).canLoadMore(loadedCount: 0), isFalse);
      expect(page(5, hasMore: true).canLoadMore(loadedCount: 5), isTrue);
    });

    test('repository sends page=1 & limit=20 by default', () async {
      final source = _RemoteSourceMock();
      when(
        () => source.getNotifications(
          page: 1,
          limit: 20,
          status: 'unread',
          search: null,
          category: null,
        ),
      ).thenAnswer((_) async => {'data': <dynamic>[]});

      final result = await NotificationRepositoryImpl(
        source,
      ).getNotifications(status: 'unread');

      expect(result.pageSize, 20);
      expect(result.currentPage, 1);
      verify(
        () => source.getNotifications(
          page: 1,
          limit: 20,
          status: 'unread',
          search: null,
          category: null,
        ),
      ).called(1);
    });
  });

  group('provider paging and filters', () {
    (ProviderContainer, NotificationListNotifier) boot(
      NotificationRepository repository,
    ) {
      final container = ProviderContainer(
        overrides: [
          notificationRepositoryProvider.overrideWithValue(repository),
        ],
      );
      final sub = container.listen(notificationListProvider, (_, _) {});
      addTearDown(sub.close);
      addTearDown(container.dispose);
      return (container, container.read(notificationListProvider.notifier));
    }

    List<NotificationItem> unreadItems(int count) => List.generate(
      count,
      (i) => NotificationItem(
        id: 'n$i',
        title: 'Notice $i',
        message: 'Body',
        createdAt: DateTime.now(),
      ),
    );

    test('Unread filter on Read tab switches to Unread tab', () async {
      final repository = _NotificationRepositoryFake();
      final (container, notifier) = boot(repository);
      await Future<void>.delayed(Duration.zero);
      notifier.selectTab(NotificationTab.Read);
      await Future<void>.delayed(Duration.zero);
      final before = repository.requests.length;

      notifier.applyCategoryFilter('Unread');
      await Future<void>.delayed(Duration.zero);

      final state = container.read(notificationListProvider);
      expect(state.selectedTab, NotificationTab.unread);
      expect(state.selectedCategory, 'All');
      expect(repository.requests.length, before + 1);
      expect(repository.requests.last.status, 'unread');
      expect(repository.requests.last.category, isNull);
      expect(
        state.filteredNotifications.map((e) => e.id),
        containsAll(['unread-shoot', 'unread-meeting']),
      );
    });

    test('first request sends page 1 and limit 20', () async {
      final repository = _NotificationRepositoryFake();
      boot(repository);
      await Future<void>.delayed(Duration.zero);
      expect(repository.requests.first.page, 1);
      expect(repository.requests.first.limit, 20);
    });

    test('load-more stops when the server repeats a page', () async {
      final repository = _RepeatingPageRepository(items: unreadItems(20));
      final (container, notifier) = boot(repository);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(notificationListProvider).hasMore, isTrue);

      await notifier.loadMore();
      expect(container.read(notificationListProvider).hasMore, isFalse);
      final count = repository.requests.length;
      await notifier.loadMore();
      expect(repository.requests.length, count);
      expect(
        container.read(notificationListProvider).notifications,
        hasLength(20),
      );
    });

    test('retry after a load-more failure loads the next page', () async {
      final repository = _NotificationRepositoryFake(items: unreadItems(25));
      final (container, notifier) = boot(repository);
      await Future<void>.delayed(Duration.zero);

      repository.failListRequests = true;
      await notifier.loadMore();
      expect(container.read(notificationListProvider).isLoadMoreError, isTrue);

      // A later unrelated failure must not hide the pending load-more retry.
      repository
        ..failListRequests = false
        ..failMutations = true;
      await notifier.markAsRead('n0');
      expect(container.read(notificationListProvider).errorMessage, isNotNull);
      expect(container.read(notificationListProvider).isLoadMoreError, isTrue);

      await notifier.retryFailedRequest();
      expect(repository.requests.last.page, 2);
      expect(
        container.read(notificationListProvider).notifications,
        hasLength(25),
      );
    });
  });

  testWidgets('tapping a card opens it without marking it read', (
    tester,
  ) async {
    final repository = _NotificationRepositoryFake();
    final push = PushNotificationService.forTesting(
      messaging: _MessagingMock(),
      localNotifications: _LocalNotificationsMock(),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationRepositoryProvider.overrideWithValue(repository),
          pushNotificationServiceProvider.overrideWithValue(push),
        ],
        child: MaterialApp(
          home: NotificationSectionScreen(
            args: const NotificationSectionScreenArgs(
              sectionTitle: 'Today',
              isTodaySection: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review Changes'));
    await tester.pumpAndSettle();

    // Routed (held as pending: no router attached in tests) but not read.
    expect(push.pendingPayload?.title, 'Shoot update');
    expect(repository.markAsReadCalls, 0);
    expect(repository.items.first.isRead, isFalse);
    expect(find.text('Lens ready'), findsOneWidget);
  });

  testWidgets('Earlier section lists items older than yesterday', (
    tester,
  ) async {
    final repository = _NotificationRepositoryFake();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp(
          home: NotificationSectionScreen(
            args: const NotificationSectionScreenArgs(
              sectionTitle: 'Earlier',
              isTodaySection: false,
              isEarlierSection: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Call at 3'), findsOneWidget);
    expect(find.text('Lens ready'), findsNothing);
  });

  testWidgets('notification screen shows an Earlier header', (tester) async {
    final repository = _NotificationRepositoryFake();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(home: NotificationScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Earlier'), findsOneWidget);
  });

  testWidgets('search text is restored when the screen reopens', (
    tester,
  ) async {
    final repository = _NotificationRepositoryFake();
    final container = ProviderContainer(
      overrides: [notificationRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    final keepAlive = container.listen(notificationListProvider, (_, _) {});
    addTearDown(keepAlive.close);
    container.read(notificationListProvider.notifier).setSearchQuery('lens');
    await tester.pump(const Duration(milliseconds: 600));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: NotificationScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<TextField>(find.byType(TextField))
          .any((field) => field.controller?.text == 'lens'),
      isTrue,
    );
  });
}

/// Server that ignores `page` and always returns the first page with
/// `hasMore: true`.
class _RepeatingPageRepository extends _NotificationRepositoryFake {
  _RepeatingPageRepository({super.items});

  @override
  Future<NotificationPage> getNotifications({
    int page = 1,
    int limit = 20,
    String? status,
    String? search,
    String? category,
  }) async {
    final first = await super.getNotifications(
      limit: limit,
      status: status,
      search: search,
      category: category,
    );
    return NotificationPage(
      items: first.items,
      currentPage: page,
      pageSize: limit,
      hasMore: true,
    );
  }
}

void _noop() {}
