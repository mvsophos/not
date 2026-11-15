import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:secretary_bird/models/notification_item.dart';
import 'package:secretary_bird/storage/notification_storage.dart';
import 'package:secretary_bird/utils/app_constants.dart';

class RepeatScheduler {
  RepeatScheduler._();

  /// Состояние спам-цепочки (каждые N минут до прочтения или до
  /// истечения окна AppConstants.spamDurationMinutes).
  static const String _spamStatePrefix = 'repeat_scheduler_';

  /// Состояние запланированного срабатывания повторяющегося
  /// уведомления с автоперепланированием. Срабатывает через
  /// фоновый isolate даже когда приложение закрыто.
  static const String _fireStatePrefix = 'fire_scheduler_';

  /// Смещение ID alarm'а спам-цепочки, чтобы не пересекаться
  /// с ID fire-alarm'а (он равен id уведомления).
  static const int _spamAlarmIdOffset = 1000000;

  /// Ключ SharedPreferences с путём к боксам Hive.
  /// Основной isolate сохраняет его при старте, фоновый isolate
  /// открывает бокс по этому пути.
  static const String _hivePathKey = 'hive_storage_path';

  static String _spamStateKey(int notificationId) {
    return '$_spamStatePrefix$notificationId';
  }

  static String _fireStateKey(int notificationId) {
    return '$_fireStatePrefix$notificationId';
  }

  static int _spamAlarmId(int notificationId) {
    return notificationId + _spamAlarmIdOffset;
  }

  static Future<void> initialize({String? hivePath}) async {
    if (kIsWeb) return;

    await AndroidAlarmManager.initialize();

    if (hivePath != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_hivePathKey, hivePath);
    }
  }

  // ---------------------------------------------------------------------------
  // Спам-окно: чистые проверки, удобные для тестирования.
  // ---------------------------------------------------------------------------

  /// Истекло ли спам-окно: прошло ли с его начала
  /// не меньше AppConstants.spamDurationMinutes минут.
  static bool isSpamWindowExpired(DateTime startedAt, DateTime now) {
    return now.difference(startedAt).inMinutes >=
        AppConstants.spamDurationMinutes;
  }

  /// Попадает ли следующий показ уведомления в спам-окно.
  static bool isNextFireInsideWindow(DateTime startedAt, DateTime nextTime) {
    final windowEnd = startedAt.add(
      const Duration(minutes: AppConstants.spamDurationMinutes),
    );
    return nextTime.isBefore(windowEnd);
  }

  // ---------------------------------------------------------------------------
  // Спам: повторные напоминания до прочтения.
  // ---------------------------------------------------------------------------

  /// Запускает цепочку повторных уведомлений.
  ///
  /// notificationId остаётся стабильным.
  ///
  /// [resetWindow] — начать спам-окно заново (используется при
  /// перепланировании уведомления вручную: двойная стрелка на карточке).
  static Future<void> scheduleNext(
    NotificationItem item, {
    required bool exact,
    bool resetWindow = false,
  }) async {
    if (kIsWeb || !item.hasSpam) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();

    // Окно спама отсчитывается от момента срабатывания исходного
    // уведомления. Если цепочка уже была запущена — окно сохраняется,
    // чтобы изменение интервала не продлевало суммарную длительность.
    final existingRaw = prefs.getString(_spamStateKey(item.id));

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
      _spamStateKey(item.id),
      jsonEncode(state),
    );

    // На всякий случай убираем старый alarm.
    await AndroidAlarmManager.cancel(_spamAlarmId(item.id));

    final now = DateTime.now();

    final baseTime = item.scheduledAt.isAfter(now) ? item.scheduledAt : now;

    final nextTime = baseTime.add(
      Duration(minutes: item.repeatIntervalMinutes),
    );

    final scheduled = await AndroidAlarmManager.oneShotAt(
      nextTime,
      _spamAlarmId(item.id),
      _repeatAlarmCallback,
      exact: exact,
      allowWhileIdle: true,
      wakeup: true,
      rescheduleOnReboot: true,
    );
    if (!scheduled) {
      // Alarm не удалось поставить — цепочка остановится сама,
      // основной isolate перепланирует при следующем запуске.
      await prefs.remove(_spamStateKey(item.id));
    }
  }

  /// Полностью останавливает повторение конкретного уведомления:
  /// и спам-цепочку, и запланированное срабатывание (fire-alarm).
  static Future<void> cancel(int notificationId) async {
    if (kIsWeb) return;

    final prefs = await SharedPreferences.getInstance();

    // Сначала выключаем состояние.
    // Поэтому даже если callback уже начал запускаться,
    // он увидит active=false/отсутствие состояния.
    await prefs.remove(_spamStateKey(notificationId));
    await prefs.remove(_fireStateKey(notificationId));

    await AndroidAlarmManager.cancel(notificationId);
    await AndroidAlarmManager.cancel(_spamAlarmId(notificationId));
  }

  /// Останавливает все повторные уведомления.
  static Future<void> cancelAll() async {
    if (kIsWeb) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();

    final keys = prefs.getKeys().where(
          (key) =>
              key.startsWith(_spamStatePrefix) ||
              key.startsWith(_fireStatePrefix),
        );

    for (final key in keys) {
      final raw = prefs.getString(key);

      if (raw == null) continue;

      try {
        final state = jsonDecode(raw) as Map<String, dynamic>;
        final id = state['id'] as int;

        if (key.startsWith(_fireStatePrefix)) {
          await AndroidAlarmManager.cancel(id);
        } else {
          await AndroidAlarmManager.cancel(_spamAlarmId(id));
        }
      } catch (_) {
        // Повреждённое состояние планировщика просто удаляем.
      }

      await prefs.remove(key);
    }
  }

  // ---------------------------------------------------------------------------
  // Запланированные срабатывания повторяющихся уведомлений
  // с автоперепланированием.
  // ---------------------------------------------------------------------------

  /// Ставит fire-alarm на [item.scheduledAt]. Возвращает true,
  /// если срабатывание этого уведомления обрабатывается через
  /// фоновый AlarmManager (а не через zonedSchedule).
  static Future<bool> scheduleFire(
    NotificationItem item, {
    required bool exact,
  }) async {
    if (kIsWeb) return false;
    if (!item.hasRepeat || !item.autoReplanOnShow) return false;

    final prefs = await SharedPreferences.getInstance();

    final state = <String, dynamic>{
      'id': item.id,
      'item': item.toMap(),
      'exact': exact,
      'active': true,
    };

    await prefs.setString(_fireStateKey(item.id), jsonEncode(state));

    await AndroidAlarmManager.cancel(item.id);

    await AndroidAlarmManager.oneShotAt(
      item.scheduledAt,
      item.id,
      _firedAlarmCallback,
      exact: exact,
      allowWhileIdle: true,
      wakeup: true,
      rescheduleOnReboot: true,
    );

    return true;
  }

  /// Этот метод вызывается Android AlarmManager в отдельном
  /// background isolate, когда наступило время повторяющегося
  /// уведомления с автоперепланированием.
  @pragma('vm:entry-point')
  static Future<void> _firedAlarmCallback(int id) async {
    DartPluginRegistrant.ensureInitialized();

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();

    final raw = prefs.getString(_fireStateKey(id));

    // Состояния нет — уведомление отменили.
    if (raw == null) return;

    Map<String, dynamic> state;

    try {
      state = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      await prefs.remove(_fireStateKey(id));
      return;
    }

    if (state['active'] != true) {
      return;
    }

    final itemMap = state['item'];
    if (itemMap is! Map<String, dynamic>) {
      await prefs.remove(_fireStateKey(id));
      return;
    }

    final item = NotificationItem.fromMap(itemMap);
    final exact = state['exact'] as bool? ?? true;

    // Читаем актуальное состояние из Hive: уведомление могло быть
    // прочитано или уже перепланировано основным isolate.
    final current = await _readItemFromHive(id);

    if (current != null) {
      if (current.isRead || current.isArchived) {
        await prefs.remove(_fireStateKey(id));
        return;
      }

      if (current.scheduledAt.isAfter(item.scheduledAt)) {
        // Основной isolate уже перепланировал это уведомление —
        // он же поставил следующий alarm. Ничего не делаем.
        return;
      }
    }

    // Показываем уведомление.
    await _showNotification(id, item);

    // Перепланирование: сдвигаем дату на следующий повтор,
    // пропуская прошедшие даты.
    final now = DateTime.now();

    var next = item.nextScheduledDate();
    var attempts = 0;
    while (!next.isAfter(now) && attempts < 1000) {
      next = item.copyWith(scheduledAt: next).nextScheduledDate();
      attempts++;
    }

    if (!next.isAfter(now)) {
      // Будущую дату вычислить не удалось — цепочка останавливается.
      await prefs.remove(_fireStateKey(id));
      return;
    }

    final updated = item.copyWith(scheduledAt: next);

    // Записываем сдвиг в Hive, чтобы основной isolate увидел
    // новую дату и не перепланировал повторно.
    await _writeItemToHive(updated);

    // Обновляем состояние и ставим следующий alarm.
    await prefs.setString(
      _fireStateKey(id),
      jsonEncode(<String, dynamic>{
        'id': id,
        'item': updated.toMap(),
        'exact': exact,
        'active': true,
      }),
    );

    await AndroidAlarmManager.oneShotAt(
      next,
      id,
      _firedAlarmCallback,
      exact: exact,
      allowWhileIdle: true,
      wakeup: true,
      rescheduleOnReboot: true,
    );
  }

  // ---------------------------------------------------------------------------
  // Доступ к Hive из фонового isolate.
  // ---------------------------------------------------------------------------

  static Future<Box<String>?> _openNotificationsBox() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final path = prefs.getString(_hivePathKey);

      if (path == null) return null;

      Hive.init(path);
      return await Hive.openBox<String>('notifications');
    } catch (_) {
      return null;
    }
  }

  static Future<NotificationItem?> _readItemFromHive(int id) async {
    try {
      final box = await _openNotificationsBox();
      if (box == null) return null;

      final raw = box.get(id.toString());
      final item = raw == null
          ? null
          : NotificationItem.fromMap(jsonDecode(raw) as Map<String, dynamic>);

      await box.close();
      return item;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _writeItemToHive(NotificationItem item) async {
    try {
      final box = await _openNotificationsBox();
      if (box == null) return;

      await box.put(item.id.toString(), jsonEncode(item.toMap()));
      await box.close();

      // Сообщаем основному isolate, что данные на диске изменились.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        NotificationStorage.dirtyFlagKey,
        DateTime.now().millisecondsSinceEpoch.toString(),
      );
    } catch (_) {
      // Не удалось записать — основной isolate перепланирует сам.
    }
  }

  // ---------------------------------------------------------------------------
  // Показ уведомления из фонового isolate.
  // ---------------------------------------------------------------------------

  static Future<void> _showNotification(int id, NotificationItem item) async {
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'reminder_channel',
        'Напоминания',
        channelDescription: 'Канал для пользовательских напоминаний',
        importance: Importance.max,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
        sound: _getAndroidSound(item.soundName, item.soundType),
        vibrationPattern: item.vibrationEnabled
            ? Int64List.fromList(item.vibrationPattern)
            : null,
      ),
    );

    final plugin = FlutterLocalNotificationsPlugin();

    const initializationSettings = InitializationSettings(
      android: AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      ),
    );

    await plugin.initialize(initializationSettings);

    // Удаляем предыдущее отображение этого напоминания, чтобы
    // стабильный ID не превратился в "обновление" существующего.
    await plugin.cancel(id);

    await plugin.show(
      id,
      item.title,
      item.body,
      details,
      payload: id.toString(),
    );
  }

  // ---------------------------------------------------------------------------
  // Фоновый колбэк спам-цепочки.
  // ---------------------------------------------------------------------------

  /// Этот метод вызывается Android AlarmManager в отдельном
  /// background isolate.
  @pragma('vm:entry-point')
  static Future<void> _repeatAlarmCallback(int alarmId) async {
    // Alarm зарегистрирован со смещением — восстанавливаем id уведомления.
    final id = alarmId - _spamAlarmIdOffset;
    DartPluginRegistrant.ensureInitialized();

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();

    final raw = prefs.getString(_spamStateKey(id));

    // Пользователь уже прочитал уведомление,
    // либо состояние планировщика больше не существует.
    if (raw == null) return;

    Map<String, dynamic> state;

    try {
      state = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      await prefs.remove(_spamStateKey(id));
      return;
    }

    if (state['active'] != true) {
      return;
    }

    final title = state['title'] as String? ?? '';
    final body = state['body'] as String? ?? '';

    final intervalMinutes = state['repeatIntervalMinutes'] as int? ?? 0;

    if (intervalMinutes <= 0) {
      await prefs.remove(_spamStateKey(id));
      return;
    }

    // Суммарная длительность спама ограничена константой:
    // когда с начала окна прошло больше spamDurationMinutes минут,
    // повторные уведомления прекращаются автоматически.
    final startedAtMs = state['startedAt'] as int?;
    if (startedAtMs != null) {
      final startedAt = DateTime.fromMillisecondsSinceEpoch(startedAtMs);

      if (isSpamWindowExpired(startedAt, DateTime.now())) {
        await prefs.remove(_spamStateKey(id));
        await AndroidAlarmManager.cancel(_spamAlarmId(id));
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

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'reminder_channel',
        'Напоминания',
        channelDescription: 'Канал для пользовательских напоминаний',
        importance: Importance.max,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
        sound: _getAndroidSound(soundName, soundType),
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
    if (startedAtMs != null &&
        !isNextFireInsideWindow(
          DateTime.fromMillisecondsSinceEpoch(startedAtMs),
          nextTime,
        )) {
      await prefs.remove(_spamStateKey(id));
      return;
    }

    await AndroidAlarmManager.oneShotAt(
      nextTime,
      _spamAlarmId(id),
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
