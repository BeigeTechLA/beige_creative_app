import 'package:beige_creative_app/core/notifications/notification_payload.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final event in ['profile', 'profile_updated', 'account_updated']) {
    test('$event routes to profile rather than files', () {
      expect(
        NotificationPayload.fromMap({'type': event}).type,
        NotificationType.profile,
      );
    });
  }

  for (final entry in {
    'messages': NotificationType.chat,
    'shoots': NotificationType.booking,
    'meetings': NotificationType.meeting,
    'files': NotificationType.files,
    'account': NotificationType.profile,
  }.entries) {
    test('topic ${entry.key} takes precedence over conflicting event', () {
      expect(
        NotificationPayload.fromMap({'topic': entry.key, 'event': 'chat'}).type,
        entry.value,
      );
    });
  }
  for (final key in [
    'chat_room_id',
    'chatRoomId',
    'room_id',
    'roomId',
    'chat_id',
    'chatId',
    'conversation_id',
    'conversationId',
  ]) {
    test('chat alias $key accepts numeric identifiers', () {
      final payload = NotificationPayload.fromMap({key: 42});
      expect(payload.type, NotificationType.chat);
      expect(payload.chatId, '42');
    });
  }
  for (final key in [
    'booking_id',
    'bookingId',
    'shoot_id',
    'order_id',
    'project_id',
    'projectId',
    'id',
  ]) {
    test('booking alias $key maps identifier', () {
      final payload = NotificationPayload.fromMap({
        'type': 'booking',
        key: 123,
      });
      expect(payload.bookingId, '123');
    });
  }
  test('nested payload fills missing fields while top-level fields win', () {
    final payload = NotificationPayload.fromMap({
      'type': 'chat',
      'chat_id': 'outer',
      'payload': {'chat_id': 'inner', 'title': 'Nested'},
    });
    expect(payload.chatId, 'outer');
    expect(payload.title, 'Nested');
  });
  test('type and topic tolerate casing and surrounding whitespace', () {
    expect(
      NotificationPayload.fromMap({'type': ' BOOKING_CREATED '}).type,
      NotificationType.booking,
    );
    expect(
      NotificationPayload.fromMap({'topic': ' MESSAGES '}).type,
      NotificationType.chat,
    );
  });
  test('empty values fall through to another alias', () {
    expect(
      NotificationPayload.fromMap({
        'chat_id': '',
        'conversation_id': '42',
      }).chatId,
      '42',
    );
  });
  test('notification title and body override data text', () {
    final payload = NotificationPayload.fromRemoteMessage(
      const RemoteMessage(
        data: {'title': 'data', 'body': 'data'},
        notification: RemoteNotification(title: 'Alert', body: 'Preview'),
      ),
    );
    expect(payload.title, 'Alert');
    expect(payload.body, 'Preview');
  });
  test('data-only text aliases are retained', () {
    final payload = NotificationPayload.fromRemoteMessage(
      const RemoteMessage(data: {'subject': 'Subject', 'content': 'Text'}),
    );
    expect(payload.title, 'Subject');
    expect(payload.body, 'Text');
  });
  test('empty payload has safe unknown type and no identifiers', () {
    final payload = NotificationPayload.fromMap({});
    expect(payload.type, NotificationType.unknown);
    expect(payload.chatId, isNull);
    expect(payload.bookingId, isNull);
    expect(payload.targetRoute, isNull);
  });
  test('malformed nested scalar is ignored', () {
    expect(
      NotificationPayload.fromMap({'payload': 'invalid'}).type,
      NotificationType.unknown,
    );
  });
  test('raw map is copied for later serialization', () {
    final data = <String, dynamic>{'type': 'meeting', 'meeting_id': '7'};
    final payload = NotificationPayload.fromMap(data);
    data['meeting_id'] = 'changed';
    expect(payload.rawMap['meeting_id'], '7');
    expect(payload.meetingId, '7');
  });
}
