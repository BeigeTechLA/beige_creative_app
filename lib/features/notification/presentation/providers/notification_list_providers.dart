import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/utils/error_formatter.dart';
import '../../data/repositories/notification_repository_impl.dart';
import '../../data/sources/notification_remote_source.dart';
import '../../domain/models/notification_counts.dart';
import '../../domain/models/notification_item.dart';
import '../../domain/repositories/notification_repository.dart';

/// Available tabs for filtering notifications.
enum NotificationTab { unread, Read }

final notificationRemoteSourceProvider = Provider<NotificationRemoteSource>(
  (ref) => NotificationRemoteSource(ref.read(dioClientProvider)),
);

final notificationRepositoryProvider = Provider<NotificationRepository>(
  (ref) =>
      NotificationRepositoryImpl(ref.read(notificationRemoteSourceProvider)),
);

final notificationCountProvider =
    FutureProvider.autoDispose<NotificationCounts>((ref) async {
      final repo = ref.read(notificationRepositoryProvider);
      return repo.getNotificationCounts();
    });

@immutable
class NotificationListState {
  const NotificationListState({
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = true,
    this.currentPage = 0,
    this.pageSize = NotificationListState.defaultPageSize,
    this.isLoadMoreError = false,
    this.isMarkingAllAsRead = false,
    this.notifications = const [],
    this.selectedTab = NotificationTab.unread,
    this.searchQuery = '',
    this.selectedCategory = 'All',
    this.errorMessage,
  });

  /// Requested page size. The server's `per_page` replaces it once reported.
  static const int defaultPageSize = 20;

  /// Filter-sheet option that switches to the Unread tab instead of filtering
  /// by category.
  static const String unreadFilter = 'Unread';

  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final int currentPage;
  final int pageSize;
  final bool isLoadMoreError;
  final bool isMarkingAllAsRead;
  final List<NotificationItem> notifications;
  final NotificationTab selectedTab;
  final String searchQuery;
  final String selectedCategory;
  final String? errorMessage;

  /// Keep each tab and active filter accurate if the API returns broad results.
  List<NotificationItem> get filteredNotifications {
    final query = searchQuery.trim().toLowerCase();
    return notifications.where((item) {
      if (selectedTab == NotificationTab.unread && item.isRead) return false;
      if (selectedTab == NotificationTab.Read && !item.isRead) return false;
      if (query.isNotEmpty &&
          !'${item.title} ${item.message} ${item.senderName ?? ''}'
              .toLowerCase()
              .contains(query)) {
        return false;
      }
      if (selectedCategory != 'All' &&
          (item.category ?? '').toLowerCase() !=
              selectedCategory.toLowerCase()) {
        return false;
      }
      return true;
    }).toList();
  }

  int get unreadCount => notifications.where((n) => !n.isRead).length;

  NotificationListState copyWith({
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    int? currentPage,
    int? pageSize,
    bool? isLoadMoreError,
    bool? isMarkingAllAsRead,
    List<NotificationItem>? notifications,
    NotificationTab? selectedTab,
    String? searchQuery,
    String? selectedCategory,
    String? errorMessage,
    bool clearError = false,
  }) {
    return NotificationListState(
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      currentPage: currentPage ?? this.currentPage,
      pageSize: pageSize ?? this.pageSize,
      isLoadMoreError: isLoadMoreError ?? this.isLoadMoreError,
      isMarkingAllAsRead: isMarkingAllAsRead ?? this.isMarkingAllAsRead,
      notifications: notifications ?? this.notifications,
      selectedTab: selectedTab ?? this.selectedTab,
      searchQuery: searchQuery ?? this.searchQuery,
      selectedCategory: selectedCategory ?? this.selectedCategory,
      errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
    );
  }
}

class NotificationListNotifier extends Notifier<NotificationListState> {
  int _requestGeneration = 0;
  Timer? _searchDebouncer;

  @override
  NotificationListState build() {
    ref.onDispose(() => _searchDebouncer?.cancel());
    // Initial fetch
    Future.microtask(fetchNotifications);
    return const NotificationListState(isLoading: true);
  }

  /// State reset shared by every action that reloads page 1.
  NotificationListState _resetPaging(NotificationListState from) =>
      from.copyWith(
        notifications: const [],
        isLoading: true,
        isLoadingMore: false,
        hasMore: true,
        currentPage: 0,
        pageSize: NotificationListState.defaultPageSize,
        isLoadMoreError: false,
        clearError: true,
      );

  Future<void> fetchNotifications() async {
    final generation = ++_requestGeneration;
    state = state.copyWith(
      isLoading: true,
      isLoadingMore: false,
      hasMore: true,
      currentPage: 0,
      pageSize: NotificationListState.defaultPageSize,
      isLoadMoreError: false,
      clearError: true,
    );
    try {
      final repo = ref.read(notificationRepositoryProvider);
      final query = _query;
      final page = await repo.getNotifications(
        page: 1,
        limit: NotificationListState.defaultPageSize,
        status: query.status,
        search: query.search,
        category: query.category,
      );
      if (generation != _requestGeneration || !ref.mounted) return;
      final notifications = page.items;
      state = state.copyWith(
        isLoading: false,
        isLoadMoreError: false,
        notifications: notifications,
        currentPage: page.currentPage,
        pageSize: page.pageSize,
        hasMore: page.canLoadMore(loadedCount: notifications.length),
      );
    } catch (e) {
      if (generation != _requestGeneration || !ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: parseErrorMessage(
          e,
          fallback: 'Unable to load notifications. Please try again.',
        ),
      );
    }
  }

  ({String status, String? search, String? category}) get _query => (
    status: state.selectedTab == NotificationTab.unread ? 'unread' : 'read',
    search: state.searchQuery.trim().isEmpty ? null : state.searchQuery.trim(),
    category: state.selectedCategory == 'All'
        ? null
        : state.selectedCategory.toLowerCase(),
  );

  Future<void> loadMore() async {
    if (state.isLoading || state.isLoadingMore || !state.hasMore) return;
    final generation = _requestGeneration;
    final nextPage = state.currentPage + 1;
    state = state.copyWith(
      isLoadingMore: true,
      isLoadMoreError: false,
      clearError: true,
    );
    try {
      final query = _query;
      final results = await ref
          .read(notificationRepositoryProvider)
          .getNotifications(
            page: nextPage,
            limit: state.pageSize,
            status: query.status,
            search: query.search,
            category: query.category,
          );
      if (generation != _requestGeneration || !ref.mounted) return;
      final ids = state.notifications.map((item) => item.id).toSet();
      final additions = results.items
          .where((item) => ids.add(item.id))
          .toList();
      final combined = [...state.notifications, ...additions];
      state = state.copyWith(
        isLoadingMore: false,
        isLoadMoreError: false,
        notifications: combined,
        currentPage: results.currentPage,
        pageSize: results.pageSize,
        // A page with nothing new means the server is repeating itself.
        hasMore:
            additions.isNotEmpty &&
            results.canLoadMore(loadedCount: combined.length),
      );
    } catch (e) {
      if (generation != _requestGeneration || !ref.mounted) return;
      state = state.copyWith(
        isLoadingMore: false,
        isLoadMoreError: true,
        errorMessage: parseErrorMessage(
          e,
          fallback: 'Unable to load more notifications. Please try again.',
        ),
      );
    }
  }

  void selectTab(NotificationTab tab) {
    _searchDebouncer?.cancel();
    state = _resetPaging(state).copyWith(selectedTab: tab);
    fetchNotifications();
  }

  /// Retries the last failed list request: the next page after a load-more
  /// failure, otherwise page 1.
  Future<void> retryFailedRequest() async {
    if (state.isLoadMoreError) {
      await loadMore();
      return;
    }
    await fetchNotifications();
  }

  void setSearchQuery(String query) {
    if (state.searchQuery == query) return;
    _requestGeneration++;
    state = _resetPaging(state).copyWith(searchQuery: query, hasMore: false);

    _searchDebouncer?.cancel();
    _searchDebouncer = Timer(const Duration(milliseconds: 500), () {
      fetchNotifications();
    });
  }

  /// Applies a filter-sheet option. [NotificationListState.unreadFilter]
  /// switches to the Unread tab (server `status=unread`) and clears the
  /// category so the tab, list and "Mark all as read" CTA stay consistent.
  void applyCategoryFilter(String category) {
    _searchDebouncer?.cancel();
    final isUnread = category == NotificationListState.unreadFilter;
    state = _resetPaging(state).copyWith(
      selectedCategory: isUnread ? 'All' : category,
      selectedTab: isUnread ? NotificationTab.unread : null,
    );
    fetchNotifications();
  }

  Future<void> markAsRead(String id) async {
    try {
      final repo = ref.read(notificationRepositoryProvider);
      await repo.markAsRead(id);
      if (!ref.mounted) return;

      final updated = state.notifications.map((item) {
        if (item.id == id) {
          return item.copyWith(isRead: true);
        }
        return item;
      }).toList();

      state = state.copyWith(notifications: updated);
      ref.invalidate(notificationCountProvider);
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        errorMessage: parseErrorMessage(
          e,
          fallback: 'Unable to mark this notification as read.',
        ),
      );
    }
  }

  Future<void> markAsUnread(String id) async {
    try {
      final repo = ref.read(notificationRepositoryProvider);
      await repo.markAsUnread(id);

      final updated = state.notifications.map((item) {
        if (item.id == id) {
          return item.copyWith(isRead: false);
        }
        return item;
      }).toList();

      state = state.copyWith(notifications: updated);
      ref.invalidate(notificationCountProvider);
    } catch (e) {
      state = state.copyWith(
        errorMessage: parseErrorMessage(
          e,
          fallback: 'Unable to mark this notification as unread.',
        ),
      );
    }
  }

  Future<void> markAllAsRead() async {
    try {
      state = state.copyWith(isMarkingAllAsRead: true);
      final repo = ref.read(notificationRepositoryProvider);
      await repo.markAllAsRead();

      final updated = state.notifications
          .map((item) => item.copyWith(isRead: true))
          .toList();
      state = state.copyWith(notifications: updated, isMarkingAllAsRead: false);
      ref.invalidate(notificationCountProvider);
    } catch (e) {
      state = state.copyWith(
        isMarkingAllAsRead: false,
        errorMessage: parseErrorMessage(
          e,
          fallback: 'Unable to mark notifications as read.',
        ),
      );
    }
  }

  Future<void> markMultipleAsRead(List<String> ids) async {
    if (ids.isEmpty) return;
    try {
      state = state.copyWith(isMarkingAllAsRead: true);
      final repo = ref.read(notificationRepositoryProvider);

      // Call markAsRead for each id concurrently
      await Future.wait(ids.map((id) => repo.markAsRead(id)));

      final updated = state.notifications.map((item) {
        if (ids.contains(item.id)) {
          return item.copyWith(isRead: true);
        }
        return item;
      }).toList();

      state = state.copyWith(notifications: updated, isMarkingAllAsRead: false);
      ref.invalidate(notificationCountProvider);
    } catch (e) {
      state = state.copyWith(
        isMarkingAllAsRead: false,
        errorMessage: parseErrorMessage(
          e,
          fallback: 'Unable to mark notifications as read.',
        ),
      );
    }
  }

  Future<void> deleteNotification(String id) async {
    try {
      final repo = ref.read(notificationRepositoryProvider);
      await repo.deleteNotification(id);

      final updated = state.notifications
          .where((item) => item.id != id)
          .toList();
      state = state.copyWith(notifications: updated);
      ref.invalidate(notificationCountProvider);
    } catch (e) {
      state = state.copyWith(
        errorMessage: parseErrorMessage(
          e,
          fallback: 'Unable to delete this notification.',
        ),
      );
    }
  }

  Future<NotificationItem?> getNotificationDetails(String id) async {
    try {
      return await ref
          .read(notificationRepositoryProvider)
          .getNotificationDetails(id);
    } catch (e) {
      state = state.copyWith(
        errorMessage: parseErrorMessage(
          e,
          fallback: 'Unable to load notification details.',
        ),
      );
      return null;
    }
  }
}

final notificationListProvider =
    NotifierProvider.autoDispose<
      NotificationListNotifier,
      NotificationListState
    >(NotificationListNotifier.new);
