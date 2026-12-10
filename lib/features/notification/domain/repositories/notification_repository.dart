import 'package:beige_creative_app/features/notification/domain/models/notification_counts.dart';
import 'package:beige_creative_app/features/notification/domain/models/notification_item.dart';
import 'package:beige_creative_app/features/notification/domain/models/notification_page.dart';

/// Abstract contract for push notification operations.
abstract class NotificationRepository {
  /// Saves the device FCM token on the server (`POST /push-notifications/tokens`).
  Future<void> saveFcmToken({
    required String fcmToken,
    required String sessionId,
  });

  /// Removes the device FCM token on logout (`DELETE /push-notifications/tokens`).
  Future<void> removeFcmToken({
    required String sessionId,
  });

  /// Fetches one page of notifications. Always sends `page` and `limit`;
  /// server pagination metadata in the response overrides them when present.
  Future<NotificationPage> getNotifications({
    int page = 1,
    int limit = 20,
    String? status,
    String? search,
    String? category,
  });

  /// Fetches unread notification count
  Future<NotificationCounts> getNotificationCounts();

  /// Fetches details of a single notification
  Future<NotificationItem> getNotificationDetails(String id);

  /// Marks a single notification as read
  Future<void> markAsRead(String id);

  /// Marks a single notification as unread
  Future<void> markAsUnread(String id);

  /// Marks all notifications as read
  Future<void> markAllAsRead();

  /// Deletes a notification
  Future<void> deleteNotification(String id);
}
