import '../../domain/models/notification_item.dart';

class NotificationListResponseDto {
  final List<NotificationItem> data;
  final int totalCount;
  final int unreadCount;
  final int currentPage;
  final int? pageSize;
  final int? totalPages;
  final bool? hasMore;

  NotificationListResponseDto({
    required this.data,
    this.totalCount = 0,
    this.unreadCount = 0,
    this.currentPage = 1,
    this.pageSize,
    this.totalPages,
    this.hasMore,
  });

  factory NotificationListResponseDto.fromJson(
    Map<String, dynamic> json, {
    int requestedPage = 1,
  }) {
    dynamic rawData = json['data'];

    // Handle { "data": { "items": [...] } } or { "data": { "data": [...] } } structure
    if (rawData is Map<String, dynamic>) {
      if (rawData['items'] != null) {
        rawData = rawData['items'];
      } else if (rawData['data'] != null) {
        rawData = rawData['data'];
      }
    } else if (rawData == null && json['items'] != null) {
      rawData = json['items'];
    }

    final ids = <String>{};
    final list = (rawData as List?)
            ?.whereType<Map>()
            .map((e) => NotificationItemDto.fromJson(e).toDomain())
            .where((item) => item.id.isNotEmpty && ids.add(item.id))
            .toList() ??
        [];

    final pagination = _paginationMap(json);
    final resolvedTotal = _readInt(pagination, const [
      'total',
      'total_count',
      'totalCount',
      'total_records',
      'totalRecords',
    ]);
    final resolvedPage = _readInt(pagination, const [
      'current_page',
      'currentPage',
      'page',
    ]);
    final resolvedPageSize = _readInt(pagination, const [
      'per_page',
      'perPage',
      'limit',
      'page_size',
      'pageSize',
    ]);
    final resolvedTotalPages = _readInt(pagination, const [
      'last_page',
      'lastPage',
      'total_pages',
      'totalPages',
    ]);
    final resolvedHasMore = _readBool(pagination, const [
          'has_more',
          'hasMore',
          'has_next_page',
          'hasNextPage',
        ]) ??
        _readNextPage(pagination);

    int resolvedUnread = 0;
    final unreadRaw = json['unread_count'] ??
        json['unreadCount'] ??
        (json['data'] is Map ? (json['data'] as Map)['unread_count'] : null);
    if (unreadRaw is int) {
      resolvedUnread = unreadRaw;
    } else if (unreadRaw is num) {
      resolvedUnread = unreadRaw.toInt();
    } else if (unreadRaw is String) {
      resolvedUnread = int.tryParse(unreadRaw) ?? 0;
    }

    return NotificationListResponseDto(
      data: list,
      totalCount: resolvedTotal ?? list.length,
      unreadCount: resolvedUnread,
      currentPage: resolvedPage ?? requestedPage,
      pageSize: resolvedPageSize,
      totalPages: resolvedTotalPages,
      hasMore: resolvedHasMore,
    );
  }

  static Map? _paginationMap(Map<String, dynamic> json) {
    final rawData = json['data'];
    if (rawData is Map) {
      final pagination = rawData['pagination'];
      if (pagination is Map) return pagination;
      final meta = rawData['meta'];
      if (meta is Map) {
        final nestedPagination = meta['pagination'];
        if (nestedPagination is Map) return nestedPagination;
        return meta;
      }
    }
    final pagination = json['pagination'];
    if (pagination is Map) return pagination;
    final meta = json['meta'];
    if (meta is Map) {
      final nestedPagination = meta['pagination'];
      if (nestedPagination is Map) return nestedPagination;
      return meta;
    }
    if (json.keys.any(
      (key) => const {
        'total',
        'total_count',
        'totalCount',
        'current_page',
        'currentPage',
        'per_page',
        'limit',
        'last_page',
        'has_more',
        'hasMore',
      }.contains(key),
    )) {
      return json;
    }
    return null;
  }

  static int? _readInt(Map? json, List<String> keys) {
    if (json == null) return null;
    for (final key in keys) {
      final value = json[key];
      if (value is int) return value;
      if (value is num) return value.toInt();
      if (value is String) {
        final parsed = int.tryParse(value);
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  static bool? _readBool(Map? json, List<String> keys) {
    if (json == null) return null;
    for (final key in keys) {
      final value = json[key];
      if (value is bool) return value;
      if (value is num) return value != 0;
      if (value is String) {
        switch (value.toLowerCase()) {
          case 'true':
          case '1':
            return true;
          case 'false':
          case '0':
            return false;
        }
      }
    }
    return null;
  }

  static bool? _readNextPage(Map? json) {
    if (json == null || !json.containsKey('next_page_url')) return null;
    return json['next_page_url'] != null;
  }
}

class NotificationItemDto {
  final String id;
  final String title;
  final String message;
  final DateTime? createdAt;
  final bool isRead;
  final String? type;
  final String? senderName;
  final String? avatarUrl;
  final String? actionLabel;
  final String? category;
  final Map<String, dynamic>? payload;

  NotificationItemDto({
    required this.id,
    required this.title,
    required this.message,
    this.createdAt,
    this.isRead = false,
    this.type,
    this.senderName,
    this.avatarUrl,
    this.actionLabel,
    this.category,
    this.payload,
  });

  factory NotificationItemDto.fromJson(dynamic raw) {
    if (raw is! Map) {
      return NotificationItemDto(
        id: '',
        title: 'Notification',
        message: '',
      );
    }
    final json = Map<String, dynamic>.from(raw);
    final sender = json['sender'];
    final senderMap = sender is Map ? sender : const <String, dynamic>{};
    final payload = json['payload'];
    return NotificationItemDto(
      id: json['id']?.toString() ?? '',
      title: (json['title'] ?? json['subject'] ?? 'Notification').toString(),
      message: (json['message'] ?? json['body'] ?? '').toString(),
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString())?.toLocal() : null,
      isRead: json['is_read'] == 1 ||
          json['is_read'] == true ||
          json['is_read'] == '1' ||
          json['read_at'] != null ||
          json['status']?.toString().toLowerCase() == 'read',
      type: json['type']?.toString(),
      senderName: senderMap['name']?.toString() ??
          json['sender_name']?.toString() ??
          (payload is Map ? payload['sender_name']?.toString() : null),
      avatarUrl: senderMap['profile_image_url']?.toString() ??
          json['avatar_url']?.toString(),
      actionLabel: json['action_label']?.toString(),
      category: json['category']?.toString(),
      payload: payload is Map ? Map<String, dynamic>.from(payload) : null,
    );
  }

  NotificationItem toDomain() {
    return NotificationItem(
      id: id,
      title: title,
      message: message,
      createdAt: createdAt ?? DateTime.now(),
      isRead: isRead,
      type: type,
      senderName: senderName,
      avatarUrl: avatarUrl,
      actionLabel: actionLabel,
      category: category,
      payload: payload,
    );
  }
}
