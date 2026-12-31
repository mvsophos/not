import 'dart:convert';
import 'dart:ui';

import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:hive/hive.dart';
import 'package:reminder_alarm/reminder_alarm.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:secretary_bird/models/notification_item.dart';
import 'package:secretary_bird/services/reminder_details.dart';
import 'package:secretary_bird/storage/notification_storage.dart';
import 'package:secretary_bird/utils/notification_assets.dart';

@pragma('vm:entry-point')
void onReminderAction(NotificationResponse response) async {
  DartPluginRegistrant.ensureInitialized();
  await RepeatScheduler.handleAction(response);
}

class RepeatScheduler {
  RepeatScheduler._();

  static const _readPrefix = 'read_occurrence_';

  static List<AndroidNotificationAction> actions(
      int occurrence, String language) {
    final label = switch (language) {
      'ru' => 'Прочитано',
      'fr' => 'Marquer comme lu',
      _ => 'Mark as read',
    };
    return [AndroidNotificationAction('read_$occurrence', label)];
  }

  static Future<void> handleAction(NotificationResponse response) async {
    final id = response.id;
    final action = response.actionId;
    if (id == null || action == null || !action.startsWith('read_')) return;
    final occurrence = int.tryParse(action.substring(5));
    if (occurrence == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final raw = prefs.getString(_spamStateKey(id));
    if (raw == null || jsonDecode(raw)['startedAt'] != occurrence) return;
    await reminderAlarm.invokeMethod<void>('read', {
      'id': id,
      'occurrence': occurrence,
    });
  }

  static Future<bool> applyReadActions(NotificationStorage storage) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    var changed = false;
    for (final key
        in prefs.getKeys().where((k) => k.startsWith(_readPrefix)).toList()) {
      final id = int.tryParse(key.substring(_readPrefix.length));
      final item = id == null ? null : storage.getById(id);
      final occurrence = prefs.getInt(key);
      if (item != null &&
          item.hasSpam &&
          !item.isArchived &&
          !(item.hasRepeat && item.autoReplanOnShow) &&
          item.scheduledAt.millisecondsSinceEpoch == occurrence) {
        final read = item.copyWith(
            isRead: true, isArchived: true, archivedAt: DateTime.now());
        await storage.save(read);
        changed = true;
      }
      await prefs.remove(key);
    }
    return changed;
  }

  static const String _spamStatePrefix = 'repeat_scheduler_';

  /// Состояние запланированного срабатывания повторяющегося
  /// уведомления с автоперепланированием. Срабатывает через
  /// фоновый isolate даже когда приложение закрыто.
  static const String _fireStatePrefix = 'fire_scheduler_';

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

  static Future<void> initialize({String? hivePath}) async {
    if (kIsWeb) return;

    await reminderAlarm.invokeMethod<void>('restore');
    await AndroidAlarmManager.initialize();

    final prefs = await SharedPreferences.getInstance();
    if (hivePath != null) await prefs.setString(_hivePathKey, hivePath);
    await prefs.reload();
    final chains = prefs.getKeys().where((k) => k.startsWith(_spamStatePrefix));
    for (final key in chains) {
      try {
        final state = jsonDecode(prefs.getString(key)!) as Map<String, dynamic>;
        if (state['active'] != true || state.containsKey('nextAt')) continue;
        final id = state['id'] as int;
        final due =
            DateTime.fromMillisecondsSinceEpoch(state['startedAt'] as int);
        final interval = state['repeatIntervalMinutes'] as int;
        if (interval <= 0) continue;
        final next = nextReminder(due, interval);
        final now = DateTime.now();
        await _register(state, next.isAfter(now) ? next : now);
        // Старый AlarmManager использовал отдельное пространство ID.
        await AndroidAlarmManager.cancel(1000000 + id);
      } catch (error) {
        debugPrint('Failed to migrate $key: $error');
      }
    }
  }

  static bool hasActiveChain(SharedPreferences prefs, int id) =>
      prefs.containsKey(_spamStateKey(id));

  static Future<void> cancelFire(int id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_fireStateKey(id));
    await AndroidAlarmManager.cancel(id);
  }

  static DateTime nextReminder(DateTime shownAt, int minutes) =>
      shownAt.add(Duration(minutes: minutes));

  static DateTime firstReminder(NotificationItem item, DateTime now) =>
      nextReminder(item.scheduledAt.isAfter(now) ? item.scheduledAt : now,
          item.repeatIntervalMinutes);

  static Future<void> scheduleNext(
    NotificationItem item, {
    required bool exact,
    required String language,
  }) async {
    if (kIsWeb || !item.hasSpam || item.isRead || item.isArchived) return;
    final startedAtMs = item.scheduledAt.millisecondsSinceEpoch;
    final state = <String, dynamic>{
      'id': item.id,
      'title': item.title,
      'body': item.body,
      'repeatIntervalMinutes': item.repeatIntervalMinutes,
      'soundName': item.soundName,
      'soundType': item.soundType,
      'vibrationEnabled': item.vibrationEnabled,
      'amplitude': item.vibrationAmplitude,
      'vibrationPattern': item.vibrationPattern,
      'vibrationPatternName': item.vibrationPatternName,
      'exact': exact,
      'active': true,
      'startedAt': startedAtMs,
      'language': language,
    };

    await _register(state, firstReminder(item, DateTime.now()));
  }

  static Future<void> _register(
    Map<String, dynamic> state,
    DateTime next,
  ) async {
    final language = state['language'] as String? ?? 'en';
    final soundName =
        NotificationSounds.resolve(state['soundName'] as String? ?? 'default');
    state['soundName'] = soundName;
    final details = await prepareReminderDetails(
      amplitude: state['amplitude'] as int? ?? 0,
      soundName: soundName,
      soundType: state['soundType'] as String? ?? 'default',
      vibrationEnabled: state['vibrationEnabled'] as bool? ?? true,
      vibrationPattern: (state['vibrationPattern'] as List).cast<int>(),
      patternName: state['vibrationPatternName'] as String? ?? 'custom',
    );
    state.addAll({
      'nextAt': next.millisecondsSinceEpoch,
      'channelId': details.channelId,
      'channelName': details.channelName,
      'timings': details.vibrationPattern?.toList() ?? <int>[],
      'readLabel': actions(state['startedAt'] as int, language).single.title,
      'unreadLabel': switch (language) {
        'ru' => 'Не прочитано',
        'fr' => 'Non lu',
        _ => 'Unread',
      },
    });
    await reminderAlarm.invokeMethod<void>('schedule', jsonEncode(state));
  }

  /// Полностью останавливает повторение конкретного уведомления:
  /// и спам-цепочку, и запланированное срабатывание (fire-alarm).
  static Future<void> cancel(int notificationId) async {
    if (kIsWeb) return;

    final prefs = await SharedPreferences.getInstance();

    await reminderAlarm.invokeMethod<void>('cancel', notificationId);
    await prefs.remove(_fireStateKey(notificationId));
    await AndroidAlarmManager.cancel(notificationId);
  }

  /// Останавливает все повторные уведомления.
  static Future<void> cancelAll() async {
    if (kIsWeb) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();

    final keys = prefs.getKeys().toList().where(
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
          await reminderAlarm.invokeMethod<void>('cancel', id);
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
    required String language,
    bool alreadyScheduled = false,
  }) async {
    if (kIsWeb) return false;
    if (!item.hasRepeat || !item.autoReplanOnShow) {
      return false;
    }

    final prefs = await SharedPreferences.getInstance();

    final state = <String, dynamic>{
      'id': item.id,
      'item': item.toMap(),
      'alreadyScheduled': alreadyScheduled,
      'language': language,
      'exact': exact,
      'active': true,
    };

    await prefs.setString(_fireStateKey(item.id), jsonEncode(state));

    await AndroidAlarmManager.cancel(item.id);

    final scheduled = await AndroidAlarmManager.oneShotAt(
      item.scheduledAt,
      item.id,
      _firedAlarmCallback,
      exact: exact,
      allowWhileIdle: true,
      wakeup: true,
      rescheduleOnReboot: true,
    );

    if (!scheduled) await prefs.remove(_fireStateKey(item.id));
    return scheduled;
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
    final current = item.hasRepeat && item.autoReplanOnShow
        ? await _readItemFromHive(id)
        : null;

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

    final language = state['language'] as String? ?? 'en';
    await prefs.reload();
    if (prefs.getString(_fireStateKey(id)) != raw) return;
    if (state['alreadyScheduled'] != true) {
      await _showNotification(id, item, language);
      if (item.hasSpam) {
        await scheduleNext(item, exact: exact, language: language);
      }
    }
    if (!item.hasRepeat || !item.autoReplanOnShow) {
      await prefs.remove(_fireStateKey(id));
      return;
    }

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
        'language': language,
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

      // Hive Box.path указывает на файл, а Hive.init ожидает каталог.
      Hive.init(path.endsWith('.hive')
          ? path.substring(0, path.lastIndexOf('/'))
          : path);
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

  static Future<void> _showNotification(
      int id, NotificationItem item, String language) async {
    final details = NotificationDetails(
      android: await prepareReminderDetails(
        amplitude: item.vibrationAmplitude,
        soundName: item.soundName,
        soundType: item.soundType,
        vibrationEnabled: item.vibrationEnabled,
        vibrationPattern: item.vibrationPattern,
        patternName: item.vibrationPatternName,
        actions: item.hasSpam
            ? RepeatScheduler.actions(
                item.scheduledAt.millisecondsSinceEpoch, language)
            : null,
      ),
    );

    final plugin = FlutterLocalNotificationsPlugin();

    const initializationSettings = InitializationSettings(
      android: AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      ),
    );

    await plugin.initialize(initializationSettings,
        onDidReceiveBackgroundNotificationResponse: onReminderAction);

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
}
