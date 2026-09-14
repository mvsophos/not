class NotificationItem {
  final int id;
  final String title;
  final String body;
  final DateTime scheduledAt;
  final bool repeatEnabled;
  final int repeatIntervalMinutes;
  final bool isRead;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime? lastShownAt;

  NotificationItem({
    required this.id,
    required this.title,
    required this.body,
    required this.scheduledAt,
    this.repeatEnabled = false,
    this.repeatIntervalMinutes = 1,
    this.isRead = false,
    this.isArchived = false,
    required this.createdAt,
    this.lastShownAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'body': body,
      'scheduledAt': scheduledAt.millisecondsSinceEpoch,
      'repeatEnabled': repeatEnabled,
      'repeatIntervalMinutes': repeatIntervalMinutes,
      'isRead': isRead,
      'isArchived': isArchived,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'lastShownAt': lastShownAt?.millisecondsSinceEpoch,
    };
  }

  factory NotificationItem.fromMap(Map<String, dynamic> map) {
    return NotificationItem(
      id: map['id'] as int,
      title: map['title'] as String,
      body: map['body'] as String,
      scheduledAt: DateTime.fromMillisecondsSinceEpoch(map['scheduledAt'] as int),
      repeatEnabled: map['repeatEnabled'] as bool,
      repeatIntervalMinutes: map['repeatIntervalMinutes'] as int,
      isRead: map['isRead'] as bool,
      isArchived: map['isArchived'] as bool,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['createdAt'] as int),
      lastShownAt: map['lastShownAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['lastShownAt'] as int)
          : null,
    );
  }

  NotificationItem copyWith({
    DateTime? scheduledAt,
    bool? isRead,
    bool? isArchived,
    DateTime? lastShownAt,
  }) {
    return NotificationItem(
      id: id,
      title: title,
      body: body,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      repeatEnabled: repeatEnabled,
      repeatIntervalMinutes: repeatIntervalMinutes,
      isRead: isRead ?? this.isRead,
      isArchived: isArchived ?? this.isArchived,
      createdAt: createdAt,
      lastShownAt: lastShownAt ?? this.lastShownAt,
    );
  }
}
