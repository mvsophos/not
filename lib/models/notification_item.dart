class NotificationItem {
  final int id;
  final String title;
  final String body;
  final DateTime scheduledAt;
  final bool repeatEnabled;
  final int repeatIntervalMinutes;
  // Статус
  final bool isShown;       // уведомление уже показано в шторке
  final bool isRead;        // пользователь прочитал
  final bool isArchived;    // перемещено в архив
  final DateTime? archivedAt; // когда перемещено в архив
  final DateTime createdAt; // когда создано
  final DateTime? lastShownAt; // когда последний раз показано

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
    this.isShown = false,
    this.isRead = false,
    this.isArchived = false,
    this.archivedAt,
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
      'isShown': isShown,
      'isRead': isRead,
      'isArchived': isArchived,
      'archivedAt': archivedAt?.millisecondsSinceEpoch,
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
      isShown: map['isShown'] as bool? ?? false,
      isRead: map['isRead'] as bool,
      isArchived: map['isArchived'] as bool,
      archivedAt: map['archivedAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['archivedAt'] as int)
          : null,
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
    bool? isShown,
    bool? isRead,
    bool? isArchived,
    DateTime? archivedAt,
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
      isShown: isShown ?? this.isShown,
      isRead: isRead ?? this.isRead,
      isArchived: isArchived ?? this.isArchived,
      archivedAt: archivedAt ?? this.archivedAt,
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
