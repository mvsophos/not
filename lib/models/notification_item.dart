/// Тип регулярного повтора
enum RepeatType {
  none, // одноразовое
  daily, // ежедневно
  weekly, // еженедельно
  monthly, // ежемесячно
  custom, // своё значение
}

/// Единицы для custom-повтора
enum RepeatUnit {
  days,
  weeks,
  months,
}

class NotificationItem {
  final int id;
  final String title;
  final String body;
  final DateTime scheduledAt;

  // Тип регулярного повтора
  final RepeatType repeatType;
  // Единицы для custom-повтора (days/weeks/months)
  final RepeatUnit customRepeatUnit;
  // Значение для custom-повтора (например, 2 недели)
  final int customRepeatValue;

  // Интервал повтора (спам) — каждые N минут, если не прочитано
  final int repeatIntervalMinutes;

  // Перепланировать сразу при срабатывании (для повторяющихся).
  // false — ждать ручного перезапуска кнопкой с двойной стрелкой.
  final bool autoReplanOnShow;

  // Статус
  final bool isShown;
  final bool isRead;
  final bool isArchived;
  final DateTime? archivedAt;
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
    this.repeatType = RepeatType.none,
    this.customRepeatUnit = RepeatUnit.weeks,
    this.customRepeatValue = 1,
    this.repeatIntervalMinutes = 0,
    this.autoReplanOnShow = false,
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

  /// Быстрая проверка: есть ли регулярный повтор
  bool get hasRepeat => repeatType != RepeatType.none;

  /// Быстрая проверка: включён ли спам
  bool get hasSpam => repeatIntervalMinutes > 0;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'body': body,
      'scheduledAt': scheduledAt.millisecondsSinceEpoch,
      'repeatType': repeatType.name,
      'customRepeatUnit': customRepeatUnit.name,
      'customRepeatValue': customRepeatValue,
      'repeatIntervalMinutes': repeatIntervalMinutes,
      'autoReplanOnShow': autoReplanOnShow,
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

    // Парсим строковые enum-ы
    final repeatTypeName = map['repeatType'] as String? ?? 'none';
    final repeatUnitName = map['customRepeatUnit'] as String? ?? 'weeks';
    final repeatUnit = RepeatUnit.values.firstWhere(
      (e) => e.name == repeatUnitName,
      orElse: () => RepeatUnit.weeks,
    );

    return NotificationItem(
      id: map['id'] as int,
      title: map['title'] as String,
      body: map['body'] as String,
      scheduledAt:
          DateTime.fromMillisecondsSinceEpoch(map['scheduledAt'] as int),
      repeatType: RepeatType.values.firstWhere(
        (e) => e.name == repeatTypeName,
        orElse: () => RepeatType.none,
      ),
      customRepeatUnit: repeatUnit,
      customRepeatValue: map['customRepeatValue'] as int? ?? 1,
      repeatIntervalMinutes: map['repeatIntervalMinutes'] as int? ?? 0,
      autoReplanOnShow: map['autoReplanOnShow'] as bool? ?? false,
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
    String? title,
    String? body,
    DateTime? scheduledAt,
    RepeatType? repeatType,
    RepeatUnit? customRepeatUnit,
    int? customRepeatValue,
    int? repeatIntervalMinutes,
    bool? autoReplanOnShow,
    bool? isShown,
    bool? isRead,
    bool? isArchived,
    DateTime? archivedAt,
    bool clearArchivedAt = false,
    DateTime? lastShownAt,
    String? soundName,
    String? soundType,
    bool? vibrationEnabled,
    String? vibrationPatternName,
    List<int>? vibrationPattern,
  }) {
    return NotificationItem(
      id: id,
      title: title ?? this.title,
      body: body ?? this.body,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      repeatType: repeatType ?? this.repeatType,
      customRepeatUnit: customRepeatUnit ?? this.customRepeatUnit,
      customRepeatValue: customRepeatValue ?? this.customRepeatValue,
      repeatIntervalMinutes:
          repeatIntervalMinutes ?? this.repeatIntervalMinutes,
      autoReplanOnShow: autoReplanOnShow ?? this.autoReplanOnShow,
      isShown: isShown ?? this.isShown,
      isRead: isRead ?? this.isRead,
      isArchived: isArchived ?? this.isArchived,
      archivedAt: clearArchivedAt ? null : archivedAt ?? this.archivedAt,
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
