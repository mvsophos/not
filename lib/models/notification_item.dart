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

  // Звук
  final String soundName;
  final String soundType; // 'default', 'built_in', 'custom'

  // Вибрация
  final bool vibrationEnabled;
  final String vibrationPatternName;
  final List<int> vibrationPattern;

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
    this.soundName = 'default',
    this.soundType = 'default',
    this.vibrationEnabled = true,
    this.vibrationPatternName = 'medium',
    this.vibrationPattern = const [100, 500],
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
      'soundName': soundName,
      'soundType': soundType,
      'vibrationEnabled': vibrationEnabled,
      'vibrationPatternName': vibrationPatternName,
      'vibrationPattern': vibrationPattern,
    };
  }

  factory NotificationItem.fromMap(Map<String, dynamic> map) {
    final pattern = map['vibrationPattern'];
    List<int> vibrationPattern = const [100, 500];
    if (pattern is List) {
      vibrationPattern = pattern.map((e) => e as int).toList();
    }

    return NotificationItem(
      id: map['id'] as int,
      title: map['title'] as String,
      body: map['body'] as String,
      scheduledAt:
          DateTime.fromMillisecondsSinceEpoch(map['scheduledAt'] as int),
      repeatEnabled: map['repeatEnabled'] as bool,
      repeatIntervalMinutes: map['repeatIntervalMinutes'] as int,
      isRead: map['isRead'] as bool,
      isArchived: map['isArchived'] as bool,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['createdAt'] as int),
      lastShownAt: map['lastShownAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['lastShownAt'] as int)
          : null,
      soundName: map['soundName'] as String,
      soundType: map['soundType'] as String,
      vibrationEnabled: map['vibrationEnabled'] as bool,
      vibrationPatternName: map['vibrationPatternName'] as String,
      vibrationPattern: vibrationPattern,
    );
  }

  NotificationItem copyWith({
    DateTime? scheduledAt,
    bool? isRead,
    bool? isArchived,
    DateTime? lastShownAt,
    String? soundName,
    String? soundType,
    bool? vibrationEnabled,
    String? vibrationPatternName,
    List<int>? vibrationPattern,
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
      soundName: soundName ?? this.soundName,
      soundType: soundType ?? this.soundType,
      vibrationEnabled: vibrationEnabled ?? this.vibrationEnabled,
      vibrationPatternName: vibrationPatternName ?? this.vibrationPatternName,
      vibrationPattern: vibrationPattern ?? this.vibrationPattern,
    );
  }
}
