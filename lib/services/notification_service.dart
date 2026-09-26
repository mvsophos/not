import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:notification_manager/models/notification_item.dart';
import 'package:notification_manager/storage/notification_storage.dart';
import 'package:notification_manager/storage/settings_storage.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final NotificationStorage _storage = NotificationStorage();
  final SettingsStorage _settings = SettingsStorage();

  NotificationStorage get storage => _storage;
  SettingsStorage get settings => _settings;

  bool _isInitialized = false;
  bool _notificationPermissionChecked = false;
  bool _hasNotificationPermission = false;

  NotificationService._internal();

  Future<void> init() async {
    // Already initialized, return immediately
    if (_isInitialized) return;

    // Start initializing
    tz.initializeTimeZones();
    await _storage.init();
    await _settings.init();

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

  Future<void> _requestWebNotificationPermission() async {
    // На вебе браузер запросит разрешение при первом показе
  }

  // ignore: unused_element
  Future<void> _showWebNotification(String title, String body) async {
    // На вебе уведомления показываются через браузерный API
    // Для тестирования можно использовать console.log
  }

  Future<void> _checkWebNotifications() async {
    final now = DateTime.now();
    final upcoming = getUpcoming();

    for (final item in upcoming) {
      if (!item.isRead && item.scheduledAt.isBefore(now)) {
        if (now.difference(item.scheduledAt).inSeconds >= 5) {
          if (item.repeatEnabled && item.repeatIntervalMinutes >= 1) {
            final nextTime = item.scheduledAt.add(
              Duration(minutes: item.repeatIntervalMinutes),
            );
            final updated = item.copyWith(scheduledAt: nextTime);
            await _storage.save(updated);
          } else {
            await archiveNotification(item.id);
          }
        }
      }
    }
  }

  // ==================== NATIVE ====================

  Future<void> _checkUnreadNotifications() async {
    final now = DateTime.now();
    final upcoming = getUpcoming();

    for (final item in upcoming) {
      if (!item.isRead && item.scheduledAt.isBefore(now)) {
        // Буфер 5 секунд чтобы не перехватить уведомление пока оно показывается
        if (now.difference(item.scheduledAt).inSeconds >= 5) {
          if (item.repeatEnabled && item.repeatIntervalMinutes >= 1) {
            final nextTime = item.scheduledAt.add(
              Duration(minutes: item.repeatIntervalMinutes),
            );
            final updated = item.copyWith(scheduledAt: nextTime);
            await _storage.save(updated);
            await cancelScheduled(item.id);
            await _scheduleNotification(updated);
          } else {
            await archiveNotification(item.id);
          }
        }
      }
    }
  }

  Future<NotificationItem> createNotification({
    required String title,
    required String body,
    required DateTime scheduledAt,
    bool repeatEnabled = false,
    int repeatIntervalMinutes = 1,
    // Звук
    String soundName = 'default',
    String soundType = 'default',
    // Вибрация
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
      repeatEnabled: repeatEnabled,
      repeatIntervalMinutes: repeatIntervalMinutes,
      createdAt: DateTime.now(),
      soundName: soundName,
      soundType: soundType,
      vibrationEnabled: vibrationEnabled,
      vibrationPatternName: vibrationPatternName,
      vibrationPattern: vibrationPattern,
    );

    await _storage.save(item);
    await _scheduleNotification(item);
    return item;
  }

  Future<void> _scheduleNotification(NotificationItem item) async {
    if (kIsWeb) return;

    final location = tz.local;
    final tz.TZDateTime scheduledTZ =
        tz.TZDateTime.from(item.scheduledAt, location);

    // Определяем звук
    AndroidNotificationSound? androidSound;
    if (item.soundType == 'custom') {
      androidSound = UriAndroidNotificationSound(item.soundName);
    } else if (item.soundName == 'default') {
      androidSound = null; // system default
    } else {
      androidSound = UriAndroidNotificationSound(item.soundName);
    }

    // Определяем вибрацию
    Int64List? vibrationPattern;
    if (item.vibrationEnabled) {
      vibrationPattern = Int64List.fromList(item.vibrationPattern);
    }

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

    if (item.repeatEnabled) {
      await _scheduleRepeatingNotification(item, details);
    } else {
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
        payload: 'repeat',
      );
    }
  }

  Future<void> _scheduleRepeatingNotification(
    NotificationItem item,
    NotificationDetails details,
  ) async {
    final location = tz.local;
    final tz.TZDateTime nextTime =
        tz.TZDateTime.from(item.scheduledAt, location);

    final mode = _settings.useExactAlarm
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    await _plugin.zonedSchedule(
      item.id,
      item.title,
      item.body,
      nextTime,
      details,
      androidScheduleMode: mode,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: 'repeat',
    );
  }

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

  /// Перемещает в архив (отметка прочитанным)
  Future<void> markAsRead(int id) async {
    final item = _storage.getById(id);
    if (item != null) {
      final updated = item.copyWith(
        isRead: true,
        isArchived: true,
        archivedAt: DateTime.now(),
      );
      await _storage.save(updated);
      // НЕ отменяем повтор — повторяющиеся продолжают работать
      if (!item.repeatEnabled) {
        await cancelScheduled(id);
      }
    }
  }

  /// Возвращает из архива (отметка «не прочитано»)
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

  Future<void> archiveNotification(int id) async {
    await _storage.archive(id);
    await cancelScheduled(id);
  }

  Future<void> deleteNotification(int id) async {
    await cancelScheduled(id);
    await _storage.delete(id);
  }

  Future<void> cleanupExpired() async {
    await _storage.deleteExpired();
  }

  List<NotificationItem> getUpcoming() => _storage.getUpcoming();
  List<NotificationItem> getArchived() => _storage.getArchived();
  List<NotificationItem> getScheduled() => _storage.getScheduled();
  List<NotificationItem> getShown() => _storage.getShown();

  Future<void> checkUnreadNotifications() async {
    final now = DateTime.now();
    final upcoming = getUpcoming();

    for (final item in upcoming) {
      if (!item.isRead && item.scheduledAt.isBefore(now)) {
        if (now.difference(item.scheduledAt).inSeconds >= 5) {
          if (item.repeatEnabled && item.repeatIntervalMinutes >= 1) {
            final nextTime = item.scheduledAt.add(
              Duration(minutes: item.repeatIntervalMinutes),
            );
            final updated = item.copyWith(scheduledAt: nextTime);
            await _storage.save(updated);
            await cancelScheduled(item.id);
            await _scheduleNotification(updated);
          } else {
            await archiveNotification(item.id);
          }
        }
      }
    }
  }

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

  /// Перепланирует все будущие уведомления с новым режимом.
  Future<void> rescheduleAll() async {
    final all = getUpcoming();
    await cancelAll();
    for (final item in all) {
      if (item.scheduledAt.isAfter(DateTime.now())) {
        await _scheduleNotification(item);
      }
    }
  }
}
