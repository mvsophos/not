import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'package:secretary_bird/models/notification_item.dart';
import 'package:secretary_bird/services/repeat_scheduler.dart';
import 'package:secretary_bird/storage/notification_storage.dart';
import 'package:secretary_bird/storage/settings_storage.dart';

class NotificationService {
  NotificationService._internal(this._settings);

  static NotificationService? _instance;
  static Future<NotificationService> getInstance([
    SettingsStorage? settings,
  ]) async {
    if (_instance == null) {
      final resolvedSettings = settings ?? await SettingsStorage.getInstance();
      _instance = NotificationService._internal(resolvedSettings);
    }

    return _instance!;
  }

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final NotificationStorage _storage = NotificationStorage();
  final SettingsStorage _settings;

  NotificationStorage get storage => _storage;
  SettingsStorage get settings => _settings;

  bool _isInitialized = false;
  bool _notificationPermissionChecked = false;
  bool _hasNotificationPermission = false;

  Timer? _nativeCheckTimer;

  static const Duration _checkInterval = Duration(seconds: 15);
  static const Duration _overdueThreshold = Duration(seconds: 5);

  Future<void> init() async {
    if (_isInitialized) return;

    tz_data.initializeTimeZones();
    await _storage.init();

    if (kIsWeb) {
      _hasNotificationPermission = true;
      _notificationPermissionChecked = true;
      _isInitialized = true;
      return;
    }

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initializationSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _plugin.initialize(initializationSettings);

    await RepeatScheduler.initialize();

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    final permission = await androidPlugin?.requestNotificationsPermission();

    _hasNotificationPermission = permission ?? false;
    _notificationPermissionChecked = true;

    _startNativeCheckTimer();
    _isInitialized = true;
  }

  // ---------------------------------------------------------------------------
  // Регулярная проверка.
  //
  // Она нужна для продвижения регулярных повторов, если приложение запущено.
  // Повторные напоминания до прочтения обрабатывает RepeatScheduler.
  // ---------------------------------------------------------------------------

  void _startNativeCheckTimer() {
    _nativeCheckTimer?.cancel();

    _nativeCheckTimer = Timer.periodic(
      _checkInterval,
      (_) {
        checkUnreadNotifications();
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Создание уведомления.
  // ---------------------------------------------------------------------------

  Future<NotificationItem> createNotification({
    required String title,
    required String body,
    required DateTime scheduledAt,
    RepeatType repeatType = RepeatType.none,
    RepeatUnit customRepeatUnit = RepeatUnit.weeks,
    int customRepeatValue = 1,
    int repeatIntervalMinutes = 0,
    bool autoReplanOnShow = false,
    String soundName = 'default',
    String soundType = 'default',
    bool vibrationEnabled = true,
    String vibrationPatternName = 'medium',
    List<int> vibrationPattern = const [100, 500],
  }) async {
    _ensureInitialized();

    final now = DateTime.now();

    final id = now.millisecondsSinceEpoch.remainder(1000000);

    // Не перезаписываем существующее уведомление при совпадении ID.
    var uniqueId = id;
    while (_storage.getById(uniqueId) != null) {
      uniqueId = (uniqueId + 1) % 1000000;
    }

    final item = NotificationItem(
      id: uniqueId,
      title: title,
      body: body,
      scheduledAt: scheduledAt,
      repeatType: repeatType,
      customRepeatUnit: customRepeatUnit,
      customRepeatValue: customRepeatValue,
      repeatIntervalMinutes: repeatIntervalMinutes,
      autoReplanOnShow: autoReplanOnShow,
      createdAt: now,
      soundName: soundName,
      soundType: soundType,
      vibrationEnabled: vibrationEnabled,
      vibrationPatternName: vibrationPatternName,
      vibrationPattern: vibrationPattern,
    );

    await _storage.save(item);
    await _scheduleNotification(item);
    await _syncRepeatScheduler(item);

    return item;
  }

  void _ensureInitialized() {
    if (!_isInitialized) {
      throw StateError(
        'NotificationService.init() must be called before using the service.',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Редактирование существующего уведомления.
  //
  // Уведомление обновляется на месте: id и статусы (isRead, isArchived,
  // createdAt, lastShownAt) сохраняются, расписания перезапускаются заново.
  // Старая версия остаётся нетронутой, пока этот метод не вызван.
  // ---------------------------------------------------------------------------

  Future<NotificationItem> updateNotification(
    NotificationItem updated,
  ) async {
    _ensureInitialized();

    final existing = _storage.getById(updated.id);
    if (existing == null) {
      // Уведомление уже удалено — создаём заново, чтобы не потерять данные.
      return createNotification(
        title: updated.title,
        body: updated.body,
        scheduledAt: updated.scheduledAt,
        repeatType: updated.repeatType,
        customRepeatUnit: updated.customRepeatUnit,
        customRepeatValue: updated.customRepeatValue,
        repeatIntervalMinutes: updated.repeatIntervalMinutes,
        autoReplanOnShow: updated.autoReplanOnShow,
        soundName: updated.soundName,
        soundType: updated.soundType,
        vibrationEnabled: updated.vibrationEnabled,
        vibrationPatternName: updated.vibrationPatternName,
        vibrationPattern: updated.vibrationPattern,
      );
    }

    final now = DateTime.now();

    final item = updated.copyWith(
      isRead: existing.isRead,
      isArchived: existing.isArchived,
      archivedAt: existing.archivedAt,
      // Если время перенесли в будущее — снимаем пометку "показано".
      isShown:
          updated.scheduledAt.isAfter(now) ? false : existing.isShown,
      lastShownAt: existing.lastShownAt,
    );

    await _storage.save(item);
    await _cancelItemSchedules(item.id);
    await _scheduleNotification(item);
    await _syncRepeatScheduler(item);

    return item;
  }

  // ---------------------------------------------------------------------------
  // Планирование первоначального или регулярного уведомления.
  // Этот метод не создаёт цепочку повторных напоминаний.
  // ---------------------------------------------------------------------------

  Future<void> _scheduleNotification(NotificationItem item) async {
    if (kIsWeb || item.isArchived || item.isRead) return;

    final scheduledTime = tz.TZDateTime.from(
      item.scheduledAt,
      tz.local,
    );

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'reminder_channel',
        'Напоминания',
        channelDescription: 'Канал для пользовательских напоминаний',
        importance: Importance.max,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
        sound: _getAndroidSound(item),
        vibrationPattern: _getVibrationPattern(item),
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        sound: item.soundType == 'custom' ? item.soundName : null,
      ),
    );

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    final exact = _settings.useExactAlarm;

    if (exact) {
      await androidPlugin?.requestExactAlarmsPermission();
    }

    final scheduleMode = exact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    await _plugin.zonedSchedule(
      item.id,
      item.title,
      item.body,
      scheduledTime,
      details,
      androidScheduleMode: scheduleMode,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: item.id.toString(),
    );
  }

  AndroidNotificationSound? _getAndroidSound(
    NotificationItem item,
  ) {
    if (item.soundType == 'custom') {
      return UriAndroidNotificationSound(item.soundName);
    }

    if (item.soundName == 'default') {
      return null;
    }

    return UriAndroidNotificationSound(item.soundName);
  }

  Int64List? _getVibrationPattern(NotificationItem item) {
    if (!item.vibrationEnabled) return null;

    return Int64List.fromList(item.vibrationPattern);
  }

  // ---------------------------------------------------------------------------
  // Повторные напоминания до прочтения.
  // ---------------------------------------------------------------------------

  Future<void> _syncRepeatScheduler(
    NotificationItem item, {
    bool resetSpamWindow = false,
  }) async {
    debugPrint('FUCKOFF');
    if (kIsWeb) return;

    if (item.isArchived || item.isRead || !item.hasSpam) {
      await RepeatScheduler.cancel(item.id);
      return;
    }

    if (item.repeatIntervalMinutes <= 0) {
      await RepeatScheduler.cancel(item.id);
      return;
    }

    await RepeatScheduler.scheduleNext(
      item,
      exact: _settings.useExactAlarm,
      resetWindow: resetSpamWindow,
    );
  }

  Future<void> _cancelItemSchedules(int id) async {
    await _plugin.cancel(id);

    if (!kIsWeb) {
      await RepeatScheduler.cancel(id);
    }
  }

  // ---------------------------------------------------------------------------
  // Регулярные повторы: daily, weekly, monthly, custom.
  // Повторы до прочтения здесь намеренно не обрабатываются.
  // ---------------------------------------------------------------------------

  Future<void> checkUnreadNotifications() async {
    if (!_isInitialized || kIsWeb) return;

    final now = DateTime.now();
    final allItems = _storage.getAll();

    for (final item in allItems) {
      if (item.isArchived || item.isRead || item.hasSpam) {
        continue;
      }

      if (!item.hasRepeat) continue;

      // Перепланировать сразу — только если включена галочка
      // "перепланировать при срабатывании". Иначе ждём ручного
      // перезапуска кнопкой с двойной стрелкой.
      if (!item.autoReplanOnShow) continue;

      if (now.difference(item.scheduledAt) < _overdueThreshold) {
        continue;
      }

      var nextTime = _getNextScheduledDate(item);

      // Если приложение долго не запускалось, пропускаем прошедшие
      // даты до ближайшей будущей, не создавая бесконечный цикл.
      var attempts = 0;
      while (!nextTime.isAfter(now) && attempts < 1000) {
        final temporary = item.copyWith(scheduledAt: nextTime);
        final advanced = _getNextScheduledDate(temporary);

        if (!advanced.isAfter(nextTime)) break;

        nextTime = advanced;
        attempts++;
      }

      if (!nextTime.isAfter(now)) continue;

      final updated = item.copyWith(
        scheduledAt: nextTime,
        isShown: false,
      );

      await _storage.save(updated);
      await _plugin.cancel(item.id);
      await _scheduleNotification(updated);
    }
  }

  DateTime _getNextScheduledDate(NotificationItem item) {
    final scheduledAt = item.scheduledAt;

    switch (item.repeatType) {
      case RepeatType.none:
        return scheduledAt;

      case RepeatType.daily:
        return scheduledAt.add(const Duration(days: 1));

      case RepeatType.weekly:
        return scheduledAt.add(const Duration(days: 7));

      case RepeatType.monthly:
        return _addMonthsClamped(scheduledAt, 1);

      case RepeatType.custom:
        final value = item.customRepeatValue.clamp(1, 365).toInt();

        switch (item.customRepeatUnit) {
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

  // ---------------------------------------------------------------------------
  // Отмена расписания.
  // ---------------------------------------------------------------------------

  Future<void> cancelScheduled(int id) async {
    if (!kIsWeb) {
      await _plugin.cancel(id);
    }
  }

  Future<void> cancelAll() async {
    if (kIsWeb) return;

    await _plugin.cancelAll();
    await RepeatScheduler.cancelAll();
  }

  void dispose() {
    _nativeCheckTimer?.cancel();
    _nativeCheckTimer = null;
  }

  // ---------------------------------------------------------------------------
  // Архивация и прочтение.
  // ---------------------------------------------------------------------------

  Future<void> archiveOneTime(int id) async {
    final item = _storage.getById(id);
    if (item == null) return;

    final updated = item.copyWith(
      isRead: true,
      isArchived: true,
      archivedAt: DateTime.now(),
    );

    await _storage.save(updated);
    await _cancelItemSchedules(id);
  }

  Future<void> archiveNotification(int id) async {
    final item = _storage.getById(id);
    if (item == null) return;

    final updated = item.copyWith(
      isRead: true,
      isArchived: true,
      archivedAt: DateTime.now(),
    );

    await _storage.save(updated);
    await _cancelItemSchedules(id);
  }

  Future<void> archiveAllShown() async {
    final shown = getShown();

    for (final item in shown) {
      final updated = item.copyWith(
        isRead: true,
        isArchived: true,
        archivedAt: DateTime.now(),
      );

      await _storage.save(updated);
      await _cancelItemSchedules(item.id);
    }
  }

  Future<void> markAsRead(int id) async {
    final item = _storage.getById(id);
    if (item == null) return;

    final updated = item.copyWith(
      isRead: true,
      lastShownAt: DateTime.now(),
    );

    await _storage.save(updated);
    await _cancelItemSchedules(id);
  }

  Future<void> markAsUnread(int id) async {
    final item = _storage.getById(id);
    if (item == null) return;

    // Примечание: текущая модель copyWith() не умеет очищать
    // archivedAt через archivedAt: null. Это исправление нужно
    // внести в notification_item.dart отдельно.
    final updated = item.copyWith(
      isRead: false,
      isArchived: false,
      clearArchivedAt: true,
    );

    await _storage.save(updated);

    if (updated.scheduledAt.isAfter(DateTime.now())) {
      await _scheduleNotification(updated);
    }

    await _syncRepeatScheduler(updated);
  }

  Future<void> reloadNotification(int id) async {
    final item = _storage.getById(id);
    if (item == null) return;

    final now = DateTime.now();

    final nextTime = item.hasRepeat
        ? _getNextScheduledDate(item)
        : now.add(const Duration(minutes: 1));

    final updated = item.copyWith(
      scheduledAt: nextTime.isAfter(now)
          ? nextTime
          : now.add(const Duration(minutes: 1)),
      isShown: false,
      isRead: false,
      isArchived: false,
      clearArchivedAt: true,
    );

    await _storage.save(updated);
    await _cancelItemSchedules(id);
    await _scheduleNotification(updated);

    // Спам продолжается с новым интервалом-окном от новой даты.
    await _syncRepeatScheduler(updated, resetSpamWindow: true);
  }

  Future<void> deleteNotification(int id) async {
    await _cancelItemSchedules(id);
    await _storage.delete(id);
  }

  Future<void> cleanupExpired() async {
    await _storage.deleteExpired();
  }

  // ---------------------------------------------------------------------------
  // Получение уведомлений.
  // ---------------------------------------------------------------------------

  List<NotificationItem> getUpcoming() => _storage.getUpcoming();

  List<NotificationItem> getArchived() => _storage.getArchived();

  List<NotificationItem> getScheduled() => _storage.getScheduled();

  List<NotificationItem> getShown() => _storage.getShown();

  List<NotificationItem> getRegular() => _storage.getRegular();

  List<NotificationItem> getOneTime() => _storage.getOneTime();

  // ---------------------------------------------------------------------------
  // Разрешения.
  // ---------------------------------------------------------------------------

  bool get hasNotificationPermission => _hasNotificationPermission;

  bool get isNotificationPermissionChecked => _notificationPermissionChecked;

  Future<bool> requestNotificationPermission() async {
    if (kIsWeb) {
      _hasNotificationPermission = true;
      _notificationPermissionChecked = true;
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
      _notificationPermissionChecked = true;

      _hasNotificationPermission = false;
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

  // ---------------------------------------------------------------------------
  // Восстановление расписания.
  // ---------------------------------------------------------------------------

  Future<void> rescheduleAll() async {
    if (kIsWeb) return;

    await _plugin.cancelAll();
    await RepeatScheduler.cancelAll();

    final now = DateTime.now();

    for (final item in _storage.getAll()) {
      if (item.isArchived || item.isRead) continue;

      if (item.scheduledAt.isAfter(now)) {
        await _scheduleNotification(item);
      }

      if (item.hasSpam) {
        await _syncRepeatScheduler(item);
      }
    }

    await checkUnreadNotifications();
  }
}
