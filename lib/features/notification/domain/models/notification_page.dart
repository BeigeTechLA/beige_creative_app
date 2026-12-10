import 'notification_item.dart';

/// Notification items returned by one API page, including server pagination.
class NotificationPage {
  const NotificationPage({
    required this.items,
    required this.currentPage,
    required this.pageSize,
    this.totalCount,
    this.totalPages,
    this.hasMore,
  });

  final List<NotificationItem> items;
  final int currentPage;

  /// Server `per_page` when reported, otherwise the requested limit.
  final int pageSize;
  final int? totalCount;
  final int? totalPages;
  final bool? hasMore;

  bool canLoadMore({required int loadedCount}) {
    if (items.isEmpty) return false;
    if (hasMore != null) return hasMore!;
    if (totalPages != null) return currentPage < totalPages!;
    if (totalCount != null) return loadedCount < totalCount!;
    // No pagination metadata: a short page means the server ran out.
    return items.length >= pageSize;
  }
}
