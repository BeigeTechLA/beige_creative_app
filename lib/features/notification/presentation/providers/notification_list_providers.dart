import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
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
    this.isMarkingAllAsRead = false,
    this.notifications = const [],
    this.selectedTab = NotificationTab.unread,
    this.searchQuery = '',
    this.selectedCategory = 'All',
    this.errorMessage,
  });

  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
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
  static const int _pageSize = 20;
  int _page = 1;
  int _requestGeneration = 0;
  Timer? _searchDebouncer;

  @override
  NotificationListState build() {
    ref.onDispose(() => _searchDebouncer?.cancel());
    // Initial fetch
    Future.microtask(fetchNotifications);
    return const NotificationListState(isLoading: true);
  }

  Future<void> fetchNotifications() async {
    final generation = ++_requestGeneration;
    _page = 1;
    state = state.copyWith(
      isLoading: true,
      isLoadingMore: false,
      clearError: true,
    );
    try {
      final repo = ref.read(notificationRepositoryProvider);
      final query = _query;
      final notifications = await repo.getNotifications(
        page: 1,
        limit: _pageSize,
        status: query.status,
        search: query.search,
        category: query.category,
      );
      if (generation != _requestGeneration || !ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        notifications: notifications,
        hasMore: notifications.length >= _pageSize,
      );
    } catch (e) {
      if (generation != _requestGeneration || !ref.mounted) return;
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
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
    final nextPage = _page + 1;
    state = state.copyWith(isLoadingMore: true, clearError: true);
    try {
      final query = _query;
      final results = await ref
          .read(notificationRepositoryProvider)
          .getNotifications(
            page: nextPage,
            limit: _pageSize,
            status: query.status,
            search: query.search,
            category: query.category,
          );
      if (generation != _requestGeneration || !ref.mounted) return;
      _page = nextPage;
      final ids = state.notifications.map((item) => item.id).toSet();
      final additions = results.where((item) => ids.add(item.id));
      state = state.copyWith(
        isLoadingMore: false,
        notifications: [...state.notifications, ...additions],
        hasMore: results.length >= _pageSize,
      );
    } catch (e) {
      if (generation != _requestGeneration || !ref.mounted) return;
      state = state.copyWith(isLoadingMore: false, errorMessage: e.toString());
    }
  }

  void selectTab(NotificationTab tab) {
    _searchDebouncer?.cancel();
    state = state.copyWith(selectedTab: tab, notifications: []);
    fetchNotifications();
  }

  void setSearchQuery(String query) {
    if (state.searchQuery == query) return;
    _requestGeneration++;
    _page = 1;
    state = state.copyWith(
      searchQuery: query,
      isLoading: true,
      isLoadingMore: false,
      hasMore: false,
      clearError: true,
    );

    _searchDebouncer?.cancel();
    _searchDebouncer = Timer(const Duration(milliseconds: 500), () {
      fetchNotifications();
    });
  }

  void applyCategoryFilter(String category) {
    _searchDebouncer?.cancel();
    state = state.copyWith(selectedCategory: category);
    fetchNotifications();
  }

  Future<void> markAsRead(String id) async {
    try {
      final repo = ref.read(notificationRepositoryProvider);
      await repo.markAsRead(id);

      final updated = state.notifications.map((item) {
        if (item.id == id) {
          return item.copyWith(isRead: true);
        }
        return item;
      }).toList();

      state = state.copyWith(notifications: updated);
      ref.invalidate(notificationCountProvider);
    } catch (e) {
      state = state.copyWith(errorMessage: e.toString());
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
      state = state.copyWith(errorMessage: e.toString());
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
        errorMessage: e.toString(),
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
        errorMessage: e.toString(),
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
      state = state.copyWith(errorMessage: e.toString());
    }
  }

  Future<NotificationItem?> getNotificationDetails(String id) async {
    try {
      return await ref
          .read(notificationRepositoryProvider)
          .getNotificationDetails(id);
    } catch (e) {
      state = state.copyWith(errorMessage: e.toString());
      return null;
    }
  }
}

final notificationListProvider =
    NotifierProvider.autoDispose<
      NotificationListNotifier,
      NotificationListState
    >(NotificationListNotifier.new);
