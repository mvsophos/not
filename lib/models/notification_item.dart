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

  // ID родительского уведомления для спам-копий
  // Если это копия — указывает на родителя, если родитель — 0
  final int parentNotificationId;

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
  final String soundType; // 'default', 'system', 'bird' или старые 'built_in', 'custom'

  // Вибрация
  final bool vibrationEnabled;
  /// 0 — системная сила вибрации.
  final int vibrationAmplitude;
  final String vibrationPatternName;
  final List<int> vibrationPattern;

  NotificationItem({
    required this.id,
    required this.title,
    required this.body,
    required this.scheduledAt,
    this.parentNotificationId = 0,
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
    this.vibrationAmplitude = 0,
    this.vibrationPatternName = 'medium',
    this.vibrationPattern = const [100, 500],
  });

  /// Быстрая проверка: есть ли регулярный повтор
  bool get hasRepeat => repeatType != RepeatType.none;

  /// Быстрая проверка: включён ли спам
  bool get hasSpam => repeatIntervalMinutes > 0;

  /// Следующая дата по расписанию повтора (от текущей scheduledAt).
  ///
  /// Используется и в основном isolate, и в фоновом колбэке
  /// AlarmManager, поэтому живёт в модели.
  DateTime nextScheduledDate() {
    switch (repeatType) {
      case RepeatType.none:
        return scheduledAt;

      case RepeatType.daily:
        return scheduledAt.add(const Duration(days: 1));

      case RepeatType.weekly:
        return scheduledAt.add(const Duration(days: 7));

      case RepeatType.monthly:
        return _addMonthsClamped(scheduledAt, 1);

      case RepeatType.custom:
        final value = customRepeatValue.clamp(1, 365).toInt();

        switch (customRepeatUnit) {
          case RepeatUnit.days:
            return scheduledAt.add(Duration(days: value));

          case RepeatUnit.weeks:
            return scheduledAt.add(Duration(days: value * 7));

          case RepeatUnit.months:
            return _addMonthsClamped(scheduledAt, value);
        }
    }
  }

  DateTime _addMonthsClamped(DateTime date, int months) {
    final targetMonth = date.month - 1 + months;
    final targetYear = date.year + targetMonth ~/ 12;
    final normalizedMonth = targetMonth % 12 + 1;

    final lastDayOfMonth = DateTime(
      targetYear,
      normalizedMonth + 1,
      0,
    ).day;

    final day = date.day > lastDayOfMonth ? lastDayOfMonth : date.day;

    return DateTime(
      targetYear,
      normalizedMonth,
      day,
      date.hour,
      date.minute,
      date.second,
      date.millisecond,
      date.microsecond,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'parentNotificationId': parentNotificationId,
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
      'vibrationAmplitude': vibrationAmplitude,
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
      parentNotificationId: map['parentNotificationId'] as int? ?? 0,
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
      vibrationAmplitude: map['vibrationAmplitude'] as int? ?? 0,
      vibrationPatternName: map['vibrationPatternName'] as String,
      vibrationPattern: vibrationPattern,
    );
  }

  NotificationItem copyWith({
    String? title,
    String? body,
    DateTime? scheduledAt,
    int? parentNotificationId,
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
    int? vibrationAmplitude,
    String? vibrationPatternName,
    List<int>? vibrationPattern,
  }) {
    return NotificationItem(
      id: id,
      parentNotificationId: parentNotificationId ?? this.parentNotificationId,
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
      vibrationAmplitude: vibrationAmplitude ?? this.vibrationAmplitude,
      vibrationPatternName: vibrationPatternName ?? this.vibrationPatternName,
      vibrationPattern: vibrationPattern ?? this.vibrationPattern,
    );
  }
}
