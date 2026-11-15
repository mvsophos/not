import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:secretary_bird/models/notification_item.dart';
import 'package:secretary_bird/utils/app_constants.dart';

class RepeatScheduler {
  RepeatScheduler._();

  static const String _statePrefix = 'repeat_scheduler_';

  static String _stateKey(int notificationId) {
    return '$_statePrefix$notificationId';
  }

  static Future<void> initialize() async {
    if (kIsWeb) return;

    await AndroidAlarmManager.initialize();
  }

  /// Запускает цепочку повторных уведомлений.
  ///
  /// notificationId остаётся стабильным.
  /// Android AlarmManager также использует этот же ID.
  ///
  /// [resetWindow] — начать спам-окно заново (используется при
  /// перепланировании уведомления вручную: двойная стрелка на карточке).
  static Future<void> scheduleNext(
    NotificationItem item, {
    required bool exact,
    bool resetWindow = false,
  }) async {
    debugPrint('SCHEDULE NEXT: id=${item.id}, spam=${item.repeatIntervalMinutes}, scheduled=${item.scheduledAt}');
    if (kIsWeb || !item.hasSpam) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();

    // Окно спама отсчитывается от момента срабатывания исходного
    // уведомления. Если цепочка уже была запущена — окно сохраняется,
    // чтобы изменение интервала не продлевало суммарную длительность.
    final existingRaw = prefs.getString(_stateKey(item.id));

    int startedAtMs;

    if (!resetWindow && existingRaw != null) {
      try {
        final existing = jsonDecode(existingRaw) as Map<String, dynamic>;
        startedAtMs = existing['startedAt'] as int? ??
            item.scheduledAt.millisecondsSinceEpoch;
      } catch (_) {
        startedAtMs = item.scheduledAt.millisecondsSinceEpoch;
      }
    } else {
      startedAtMs = item.scheduledAt.millisecondsSinceEpoch;
    }

    final state = <String, dynamic>{
      'id': item.id,
      'title': item.title,
      'body': item.body,
      'repeatIntervalMinutes': item.repeatIntervalMinutes,
      'soundName': item.soundName,
      'soundType': item.soundType,
      'vibrationEnabled': item.vibrationEnabled,
      'vibrationPattern': item.vibrationPattern,
      'exact': exact,
      'active': true,
      'startedAt': startedAtMs,
    };

    await prefs.setString(
      _stateKey(item.id),
      jsonEncode(state),
    );

    // На всякий случай убираем старый alarm.
    await AndroidAlarmManager.cancel(item.id);

    final now = DateTime.now();

    final baseTime = item.scheduledAt.isAfter(now) ? item.scheduledAt : now;

    final nextTime = baseTime.add(
      Duration(minutes: item.repeatIntervalMinutes),
    );

    final scheduled = await AndroidAlarmManager.oneShotAt(
      nextTime,
      item.id,
      _repeatAlarmCallback,
      exact: exact,
      allowWhileIdle: true,
      wakeup: true,
      rescheduleOnReboot: true,
    );
    print('SPAM_DEBUG: alarm sched=$scheduled, id=${item.id}, nexttime=$nextTime, exact=$exact');
  }

  /// Полностью останавливает повторение конкретного уведомления.
  static Future<void> cancel(int notificationId) async {
    if (kIsWeb) return;

    final prefs = await SharedPreferences.getInstance();

    // Сначала выключаем состояние.
    // Поэтому даже если callback уже начал запускаться,
    // он увидит active=false/отсутствие состояния.
    await prefs.remove(_stateKey(notificationId));

    await AndroidAlarmManager.cancel(notificationId);
  }

  /// Останавливает все повторные уведомления.
  static Future<void> cancelAll() async {
    if (kIsWeb) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();

    final keys = prefs.getKeys().where(
          (key) => key.startsWith(_statePrefix),
        );

    for (final key in keys) {
      final raw = prefs.getString(key);

      if (raw == null) continue;

      try {
        final state = jsonDecode(raw) as Map<String, dynamic>;
        final id = state['id'] as int;

        await AndroidAlarmManager.cancel(id);
      } catch (_) {
        // Повреждённое состояние планировщика просто удаляем.
      }

      await prefs.remove(key);
    }
  }

  /// Этот метод вызывается Android AlarmManager в отдельном
  /// background isolate.
  @pragma('vm:entry-point')
  static Future<void> _repeatAlarmCallback(int id) async {
    debugPrint('Repeat Alarm fired: id=$id');
    DartPluginRegistrant.ensureInitialized();

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();

    final raw = prefs.getString(_stateKey(id));

    // Пользователь уже прочитал уведомление,
    // либо состояние планировщика больше не существует.
    if (raw == null) return;

    Map<String, dynamic> state;

    try {
      state = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      await prefs.remove(_stateKey(id));
      return;
    }

    if (state['active'] != true) {
      return;
    }

    final title = state['title'] as String? ?? '';
    final body = state['body'] as String? ?? '';

    final intervalMinutes = state['repeatIntervalMinutes'] as int? ?? 0;

    if (intervalMinutes <= 0) {
      await prefs.remove(_stateKey(id));
      return;
    }

    // Суммарная длительность спама ограничена константой:
    // когда с начала окна прошло больше spamDurationMinutes минут,
    // повторные уведомления прекращаются автоматически.
    final startedAtMs = state['startedAt'] as int?;
    if (startedAtMs != null) {
      final startedAt = DateTime.fromMillisecondsSinceEpoch(startedAtMs);
      final elapsed = DateTime.now().difference(startedAt).inMinutes;

      if (elapsed >= AppConstants.spamDurationMinutes) {
        await prefs.remove(_stateKey(id));
        await AndroidAlarmManager.cancel(id);
        return;
      }
    }

    final soundName = state['soundName'] as String? ?? 'default';

    final soundType = state['soundType'] as String? ?? 'default';

    final vibrationEnabled = state['vibrationEnabled'] as bool? ?? true;

    final vibrationPatternRaw = state['vibrationPattern'];

    final vibrationPattern = vibrationPatternRaw is List
        ? vibrationPatternRaw.map((value) => value as int).toList()
        : const <int>[100, 500];

    final androidSound = _getAndroidSound(
      soundName,
      soundType,
    );

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'reminder_channel',
        'Напоминания',
        channelDescription: 'Канал для пользовательских напоминаний',
        importance: Importance.max,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
        sound: androidSound,
        vibrationPattern:
            vibrationEnabled ? Int64List.fromList(vibrationPattern) : null,
      ),
    );

    final plugin = FlutterLocalNotificationsPlugin();

    const initializationSettings = InitializationSettings(
      android: AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      ),
    );

    await plugin.initialize(initializationSettings);

    // Удаляем предыдущее отображение этого напоминания.
    //
    // Благодаря этому стабильный ID не превращается просто
    // в "обновление" существующего notification.
    await plugin.cancel(id);

    debugPrint('repear callback fired id=${id}');
    // Показываем новое уведомление с тем же логическим ID.
    await plugin.show(
      id,
      title,
      body,
      details,
      payload: id.toString(),
    );

    // Планируем следующий alarm.
    //
    // Состояние в SharedPreferences уже содержит всё,
    // что нужно для следующего запуска.
    final nextTime = DateTime.now().add(
      Duration(minutes: intervalMinutes),
    );

    final exact = state['exact'] as bool? ?? true;

    // Если следующий интервал выходит за пределы спам-окна —
    // цепочку прекращаем: alarm больше не ставится.
    if (startedAtMs != null) {
      final windowEnd = DateTime.fromMillisecondsSinceEpoch(startedAtMs)
          .add(const Duration(minutes: AppConstants.spamDurationMinutes));

      if (!nextTime.isBefore(windowEnd)) {
        await prefs.remove(_stateKey(id));
        return;
      }
    }

    await AndroidAlarmManager.oneShotAt(
      nextTime,
      id,
      _repeatAlarmCallback,
      exact: exact,
      allowWhileIdle: true,
      wakeup: true,
      rescheduleOnReboot: true,
    );
  }

  static AndroidNotificationSound? _getAndroidSound(
    String soundName,
    String soundType,
  ) {
    if (soundType == 'custom') {
      return UriAndroidNotificationSound(soundName);
    }

    if (soundName == 'default') {
      return null;
    }

    return UriAndroidNotificationSound(soundName);
  }
}
