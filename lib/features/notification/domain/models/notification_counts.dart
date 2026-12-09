class NotificationCounts {
  final int all;
  final int unread;
  final int mentions;
  final int payments;
  final int projects;
  final int files;
  final int shoots;
  final int messages;
  final int meetings;

  const NotificationCounts({
    this.all = 0,
    this.unread = 0,
    this.mentions = 0,
    this.payments = 0,
    this.projects = 0,
    this.files = 0,
    this.shoots = 0,
    this.messages = 0,
    this.meetings = 0,
  });

  factory NotificationCounts.fromJson(Map<String, dynamic> json) {
    return NotificationCounts(
      all: _readCount(json['all']),
      unread: _readCount(json['unread']),
      mentions: _readCount(json['mentions']),
      payments: _readCount(json['payments']),
      projects: _readCount(json['projects']),
      files: _readCount(json['files']),
      shoots: _readCount(json['shoots']),
      messages: _readCount(json['messages']),
      meetings: _readCount(json['meetings']),
    );
  }

  NotificationCounts copyWith({int? unread}) => NotificationCounts(
    all: all,
    unread: unread ?? this.unread,
    mentions: mentions,
    payments: payments,
    projects: projects,
    files: files,
    shoots: shoots,
    messages: messages,
    meetings: meetings,
  );
}

int _readCount(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}
