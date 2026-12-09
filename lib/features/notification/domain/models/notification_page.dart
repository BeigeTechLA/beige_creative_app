import 'notification_item.dart';

/// Notification items returned by one API page, including server pagination.
class NotificationPage {
  const NotificationPage({
    required this.items,
    required this.currentPage,
    this.pageSize,
    this.totalCount,
    this.totalPages,
    this.hasMore,
  });

  final List<NotificationItem> items;
  final int currentPage;
  final int? pageSize;
  final int? totalCount;
  final int? totalPages;
  final bool? hasMore;

  bool canLoadMore({required int loadedCount}) {
    if (items.isEmpty) return false;
    if (hasMore != null) return hasMore!;
    if (totalPages != null) return currentPage < totalPages!;
    if (totalCount != null) return loadedCount < totalCount!;
    // Older responses may not include any pagination metadata. Continue until
    // the server returns an empty page; the provider stops repeated pages.
    return true;
  }
}
