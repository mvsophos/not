import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:secretarybird/services/repeat_scheduler.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:secretary_bird/models/notification_item.dart';
import 'package:secretary_bird/storage/notification_storage.dart';
import 'package:secretary_bird/storage/settings_storage.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static NotificationService? _instance;
  static Future<NotificationService> getInstance([SettingsStorage? settings]) async {
    if (_instance == null) {
      final storage = settings ?? await SettingsStorage.getInstance();
      _instance = NotificationService._internal(storage);
    }
    return _instance!;
  }

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final NotificationStorage _storage = NotificationStorage();
  final SettingsStorage _settings;

  NotificationService._internal(this._settings);

  NotificationStorage get storage => _storage;
  SettingsStorage get settings => _settings;

  bool _isInitialized = false;
  bool _notificationPermissionChecked = false;
  bool _hasNotificationPermission = false;

  Future<void> init() async {
    if (_isInitialized) return;

    tz.initializeTimeZones();
    await _storage.init();

    if (!kIsWeb) {
      await RepeatScheduler.initialize();
    }

    if (kIsWeb) {
      await _requestWebNotificationPermission();
      _startWebNotificationTimer();
      _isInitialized = true;
      return;
    }

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestNotificationsPermission();
    await androidPlugin?.requestExactAlarmsPermission();
    _hasNotificationPermission = true;
    _notificationPermissionChecked = true;

    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const DarwinInitializationSettings iosSettings =
        DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const InitializationSettings settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _plugin.initialize(settings);
    await RepeatScheduler.initialize();
    _startNativeCheckTimer();
    _isInitialized = true;
  }

  Timer? _webNotificationTimer;
  Timer? _nativeCheckTimer;

  void _startWebNotificationTimer() {
    _webNotificationTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      _checkWebNotifications();
    });
  }

  void _startNativeCheckTimer() {
    _nativeCheckTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      _checkUnreadNotifications();
    });
  }

  // ==================== WEB ====================

  Future<void> _requestWebNotificationPermission() async {}

  Future<void> _showWebNotification(String title, String body) async {}

  Future<void> _checkWebNotifications() async {
    final now = DateTime.now();
    final allItems = _storage.getAll();

    for (final item in allItems) {
      if (!item.isArchived && !item.isRead && item.scheduledAt.isBefore(now)) {
        if (now.difference(item.scheduledAt).inSeconds >= 5) {
          // Спам: если включён и не прочитано — перепланируем
          if (item.hasSpam && item.repeatIntervalMinutes > 0) {
            final nextTime = item.scheduledAt.add(
              Duration(minutes: item.repeatIntervalMinutes),
            );
            final updated = item.copyWith(scheduledAt: nextTime);
            await _storage.save(updated);
          }
        }
      }
    }
  }

  // ==================== NATIVE ====================

  /// Проверка непрочитанных уведомлений: спам + перепланирование регулярных
  Future<void> _checkUnreadNotifications() async {
    final now = DateTime.now();
    final allItems = _storage.getAll();

    for (final item in allItems) {
      if (!item.isArchived && !item.isRead && item.scheduledAt.isBefore(now)) {
        if (now.difference(item.scheduledAt).inSeconds >= 5) {
          // Спам-копии уже запланированы заранее — ничего делать не нужно
          // Регулярный повтор: перепланируем на следующий день/неделю/месяц
          if (item.hasRepeat && !item.hasSpam) {
            final nextTime = _getNextScheduledDate(item);
            if (nextTime.isAfter(now)) {
              final updated = item.copyWith(scheduledAt: nextTime);
              await _storage.save(updated);
              await cancelScheduled(item.id);
              await _scheduleNotification(updated);
            }
          }
        }
      }
    }
  }

  // ==================== СОЗДАНИЕ ====================

  Future<NotificationItem> createNotification({
    required String title,
    required String body,
    required DateTime scheduledAt,
    RepeatType repeatType = RepeatType.none,
    RepeatUnit customRepeatUnit = RepeatUnit.weeks,
    int customRepeatValue = 1,
    int repeatIntervalMinutes = 0,
    String soundName = 'default',
    String soundType = 'default',
    bool vibrationEnabled = true,
    String vibrationPatternName = 'medium',
    List<int> vibrationPattern = const [100, 500],
  }) async {
    final id = DateTime.now().millisecondsSinceEpoch.remainder(1000000);
    final item = NotificationItem(
      id: id,
      title: title,
      body: body,
      scheduledAt: scheduledAt,
      repeatType: repeatType,
      customRepeatUnit: customRepeatUnit,
      customRepeatValue: customRepeatValue,
      repeatIntervalMinutes: repeatIntervalMinutes,
      createdAt: DateTime.now(),
      soundName: soundName,
      soundType: soundType,
      vibrationEnabled: vibrationEnabled,
      vibrationPatternName: vibrationPatternName,
      vibrationPattern: vibrationPattern,
    );

    // Если есть спам — создаём N копий
    if (item.hasSpam) {
      await _createSpamCopies(item);
    } else {
      await _storage.save(item);
      await _scheduleNotification(item);
    }

    return item;
  }

  // ==================== СПАМ-КОПИИ ====================

  /// Максимальное количество копий для спама
  static const int _maxSpamCopies = 100;

  /// Вычисляет количество копий на основе интервала
  int _getSpamCopyCount(int intervalMinutes) {
    // Чем меньше интервал — тем меньше копий, чтобы не переполнить очередь
    final count = (_maxSpamCopies ~/ intervalMinutes).clamp(10, _maxSpamCopies);
    return count;
  }

  /// Создаёт N копий спам-уведомления
  Future<void> _createSpamCopies(NotificationItem parent) async {
    final copyCount = _getSpamCopyCount(parent.repeatIntervalMinutes);
    final copies = <NotificationItem>[];

    for (int i = 0; i < copyCount; i++) {
      final scheduledAt = parent.scheduledAt.add(
        Duration(minutes: i * parent.repeatIntervalMinutes),
      );

      final copy = NotificationItem(
        id: parent.id * 10000 + (i + 1), // Уникальный ID для копии
        title: parent.title,
        body: parent.body,
        scheduledAt: scheduledAt,
        parentNotificationId: parent.id,
        repeatType: parent.repeatType,
        customRepeatUnit: parent.customRepeatUnit,
        customRepeatValue: parent.customRepeatValue,
        repeatIntervalMinutes: parent.repeatIntervalMinutes,
        createdAt: parent.createdAt,
        soundName: parent.soundName,
        soundType: parent.soundType,
        vibrationEnabled: parent.vibrationEnabled,
        vibrationPatternName: parent.vibrationPatternName,
        vibrationPattern: parent.vibrationPattern,
      );

      copies.add(copy);
    }

    // Сохраняем все копии
    await _storage.saveAll(copies);

    // Планируем все копии
    for (final copy in copies) {
      await _scheduleNotification(copy);
    }
  }

  /// Отменяет все копии родителя (кроме архивированной)
  Future<void> _cancelAllCopies(int parentId, {int? excludeCopyId}) async {
    final copies = _storage.getCopiesByParent(parentId);
    for (final copy in copies) {
      if (copy.id != excludeCopyId) {
        await cancelScheduled(copy.id);
      }
    }
  }

  /// Пересоздаёт копии при редактировании
  Future<void> _rescheduleSpamCopies(NotificationItem parent) async {
    // Удаляем старые копии
    await _storage.deleteCopiesByParent(parent.id);
    await _cancelAllCopies(parent.id);

    // Создаём новые
    await _createSpamCopies(parent);
  }

  // ==================== ПЛАНИРОВАНИЕ ====================

  Future<void> _scheduleNotification(NotificationItem item) async {
    if (kIsWeb) return;

    final location = tz.local;
    final tz.TZDateTime scheduledTZ =
        tz.TZDateTime.from(item.scheduledAt, location);

    final androidSound = _getAndroidSound(item);
    final vibrationPattern = _getVibrationPattern(item);

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'reminder_channel',
        'Напоминания',
        channelDescription: 'Канал для пользовательских напоминаний',
        importance: Importance.max,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
        sound: androidSound,
        vibrationPattern: vibrationPattern,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        sound: item.soundType == 'custom' ? item.soundName : 'default',
      ),
    );

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestExactAlarmsPermission();

    final mode = _settings.useExactAlarm
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    await _plugin.zonedSchedule(
      item.id,
      item.title,
      item.body,
      scheduledTZ,
      details,
      androidScheduleMode: mode,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  AndroidNotificationSound? _getAndroidSound(NotificationItem item) {
    if (item.soundType == 'custom') {
      return UriAndroidNotificationSound(item.soundName);
    } else if (item.soundName == 'default') {
      return null;
    } else {
      return UriAndroidNotificationSound(item.soundName);
    }
  }

  Int64List? _getVibrationPattern(NotificationItem item) {
    if (item.vibrationEnabled) {
      return Int64List.fromList(item.vibrationPattern);
    }
    return null;
  }

  /// Вычисляет следующую дату для регулярного повтора
  DateTime _getNextScheduledDate(NotificationItem item) {
    switch (item.repeatType) {
      case RepeatType.daily:
        return item.scheduledAt.add(const Duration(days: 1));
      case RepeatType.weekly:
        return item.scheduledAt.add(const Duration(days: 7));
      case RepeatType.monthly:
        return DateTime(
          item.scheduledAt.year,
          item.scheduledAt.month + 1,
          item.scheduledAt.day,
          item.scheduledAt.hour,
          item.scheduledAt.minute,
        );
      case RepeatType.custom:
        final value = item.customRepeatValue.clamp(1, 365);
        switch (item.customRepeatUnit) {
          case RepeatUnit.days:
            return item.scheduledAt.add(Duration(days: value));
          case RepeatUnit.weeks:
            return item.scheduledAt.add(Duration(days: value * 7));
          case RepeatUnit.months:
            return DateTime(
              item.scheduledAt.year,
              item.scheduledAt.month + value,
              item.scheduledAt.day,
              item.scheduledAt.hour,
              item.scheduledAt.minute,
            );
        }
      case RepeatType.none:
        return item.scheduledAt;
    }
  }

  // ==================== УПРАВЛЕНИЕ ====================

  Future<void> cancelScheduled(int id) async {
    if (!kIsWeb) await _plugin.cancel(id);
  }

  Future<void> cancelAll() async {
    if (!kIsWeb) await _plugin.cancelAll();
  }

  void dispose() {
    _webNotificationTimer?.cancel();
    _nativeCheckTimer?.cancel();
    _webNotificationTimer = null;
    _nativeCheckTimer = null;
  }

  /// Архивирует одноразовое уведомление (галочка)
  Future<void> archiveOneTime(int id) async {
    final item = _storage.getById(id);
    if (item != null) {
      final updated = item.copyWith(
        isRead: true,
        isArchived: true,
        archivedAt: DateTime.now(),
      );
      await _storage.save(updated);
      await cancelScheduled(id);

      // Если это копия спама — отменяем все остальные
      if (item.parentNotificationId > 0) {
        await _cancelAllCopies(item.parentNotificationId, excludeCopyId: id);
      }
    }
  }

  /// Reload: перепланирует на следующий интервал + отключает спам
  Future<void> reloadNotification(int id) async {
    final item = _storage.getById(id);
    if (item == null) return;

    // Если это копия спама — удаляем все копии
    if (item.parentNotificationId > 0) {
      await _storage.deleteCopiesByParent(item.parentNotificationId);
      await _cancelAllCopies(item.parentNotificationId);
    } else {
      await cancelScheduled(id);
    }

    // Перепланируем на следующий интервал
    final nextTime = _getNextScheduledDate(item);
    final updated = item.copyWith(
      scheduledAt: nextTime,
      repeatIntervalMinutes: 0, // Отключаем спам
    );
    await _storage.save(updated);

    // Перепланируем уведомление
    await _scheduleNotification(updated);
  }

  /// Перемещает в архив
  Future<void> archiveNotification(int id) async {
    await _storage.archive(id);
    await cancelScheduled(id);
  }

  /// Архивирует все непрочитанные
  Future<void> archiveAllShown() async {
    final shown = getShown();
    for (final item in shown) {
      final updated = item.copyWith(
        isRead: true,
        isArchived: true,
        archivedAt: DateTime.now(),
      );
      await _storage.save(updated);
      await cancelScheduled(item.id);

      // Если это копия спама — отменяем все остальные
      if (item.parentNotificationId > 0) {
        await _cancelAllCopies(item.parentNotificationId, excludeCopyId: item.id);
      }
    }
  }

  /// Возвращает из архива
  Future<void> markAsUnread(int id) async {
    final item = _storage.getById(id);
    if (item != null) {
      final updated = item.copyWith(
        isRead: false,
        isArchived: false,
        archivedAt: null,
      );
      await _storage.save(updated);
    }
  }

  /// Удаляет уведомление
  Future<void> deleteNotification(int id) async {
    final item = _storage.getById(id);
    await cancelScheduled(id);
    await _storage.delete(id);

    // Если это копия спама — удаляем все остальные
    if (item != null && item.parentNotificationId > 0) {
      await _storage.deleteCopiesByParent(item.parentNotificationId);
      await _cancelAllCopies(item.parentNotificationId);
    }
  }

  /// Очищает просроченные архивные
  Future<void> cleanupExpired() async {
    await _storage.deleteExpired();
  }

  // ==================== ЗАПРОСЫ ====================

  List<NotificationItem> getUpcoming() => _storage.getUpcoming();
  List<NotificationItem> getArchived() => _storage.getArchived();
  List<NotificationItem> getScheduled() => _storage.getScheduled();
  List<NotificationItem> getShown() => _storage.getShown();
  List<NotificationItem> getRegular() => _storage.getRegular();
  List<NotificationItem> getOneTime() => _storage.getOneTime();

  Future<void> checkUnreadNotifications() async {
    final now = DateTime.now();
    final allItems = _storage.getAll();

    for (final item in allItems) {
      if (!item.isArchived && !item.isRead && item.scheduledAt.isBefore(now)) {
        if (now.difference(item.scheduledAt).inSeconds >= 5) {
          // Спам-копии уже запланированы заранее — ничего делать не нужно
          // Регулярный повтор
          if (item.hasRepeat && !item.hasSpam) {
            final nextTime = _getNextScheduledDate(item);
            if (nextTime.isAfter(now)) {
              final updated = item.copyWith(scheduledAt: nextTime);
              await _storage.save(updated);
              await cancelScheduled(item.id);
              await _scheduleNotification(updated);
            }
          }
        }
      }
    }
  }

  // ==================== РАЗРЕШЕНИЯ ====================

  bool get hasNotificationPermission => _hasNotificationPermission;
  bool get isNotificationPermissionChecked => _notificationPermissionChecked;

  Future<bool> requestNotificationPermission() async {
    if (kIsWeb) {
      _hasNotificationPermission = true;
      return true;
    }
    try {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final granted =
          await androidPlugin?.requestNotificationsPermission() ?? false;
      _hasNotificationPermission = granted;
      _notificationPermissionChecked = true;
      return granted;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestExactAlarmsPermission() async {
    if (kIsWeb) return false;
    try {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await androidPlugin?.requestExactAlarmsPermission() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Перепланирует все будущие уведомления
  Future<void> rescheduleAll() async {
    final all = getUpcoming();
    await cancelAll();
    for (final item in all) {
      if (item.scheduledAt.isAfter(DateTime.now())) {
        // Если это копия спама — пропускаем (они уже запланированы)
        if (item.parentNotificationId > 0) continue;
        await _scheduleNotification(item);
      }
    }
  }
}
