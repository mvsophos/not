import 'dart:convert';
import 'dart:io';

import 'package:reminder_alarm/reminder_alarm.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:secretary_bird/models/notification_item.dart';
import 'package:secretary_bird/services/reminder_details.dart';
import 'package:secretary_bird/services/repeat_scheduler.dart';
import 'package:secretary_bird/storage/notification_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late final Directory tempDir;
  late NotificationStorage storage;

  NotificationItem item({
    required int id,
    required DateTime scheduledAt,
    RepeatType repeatType = RepeatType.none,
    int repeatIntervalMinutes = 0,
    bool isRead = false,
    bool isArchived = false,
    DateTime? archivedAt,
  }) {
    return NotificationItem(
      id: id,
      title: 'Тест $id',
      body: '',
      scheduledAt: scheduledAt,
      repeatType: repeatType,
      repeatIntervalMinutes: repeatIntervalMinutes,
      isRead: isRead,
      isArchived: isArchived,
      archivedAt: archivedAt,
      createdAt: DateTime(2026, 1, 1),
    );
  }

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('hive_storage_test');
    Hive.init(tempDir.path);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  setUp(() async {
    await Hive.deleteBoxFromDisk('notifications');
    storage = NotificationStorage();
    await storage.init();
  });

  tearDownAll(() async {
    await Hive.deleteBoxFromDisk('notifications');
    await tempDir.delete(recursive: true);
  });

  group('NotificationStorage', () {
    test('save/getById: запись и чтение по id', () async {
      // Сериализация хранит миллисекунды — отбрасываем микросекунды.
      final now = DateTime.fromMillisecondsSinceEpoch(
        DateTime.now().millisecondsSinceEpoch,
      );
      final it = item(id: 1, scheduledAt: now.add(const Duration(hours: 1)));

      await storage.save(it);

      final loaded = storage.getById(1);
      expect(loaded, isNotNull);
      expect(loaded!.id, 1);
      expect(loaded.title, 'Тест 1');
      expect(loaded.scheduledAt, it.scheduledAt);
    });

    test('getById: несуществующий id -> null', () {
      expect(storage.getById(999), isNull);
    });

    test('getAll: сортировка по scheduledAt', () async {
      final base = DateTime(2026, 6, 1, 10, 0);
      await storage.saveAll([
        item(id: 3, scheduledAt: base.add(const Duration(days: 2))),
        item(id: 1, scheduledAt: base),
        item(id: 2, scheduledAt: base.add(const Duration(days: 1))),
      ]);

      final ids = storage.getAll().map((e) => e.id).toList();
      expect(ids, [1, 2, 3]);
    });

    test('getScheduled/getShown делят уведомления по времени срабатывания',
        () async {
      final now = DateTime.now();
      await storage
          .save(item(id: 10, scheduledAt: now.add(const Duration(hours: 1))));
      await storage.save(
          item(id: 11, scheduledAt: now.subtract(const Duration(hours: 1))));

      expect(storage.getScheduled().map((e) => e.id), [10]);
      expect(storage.getShown().map((e) => e.id), [11]);
    });

    test('getScheduled/getShown: прочитанное и архив не попадают', () async {
      final now = DateTime.now();

      await storage.save(item(
          id: 20,
          scheduledAt: now.add(const Duration(hours: 1)),
          isRead: true));
      await storage.save(item(
          id: 21,
          scheduledAt: now.subtract(const Duration(hours: 1)),
          isArchived: true));

      expect(storage.getScheduled(), isEmpty);
      expect(storage.getShown(), isEmpty);
    });

    test('archive: ставит isRead/isArchived/archivedAt', () async {
      final now = DateTime.now();
      await storage.save(item(id: 30, scheduledAt: now));

      await storage.archive(30);

      final loaded = storage.getById(30)!;
      expect(loaded.isRead, isTrue);
      expect(loaded.isArchived, isTrue);
      expect(loaded.archivedAt, isNotNull);
    });

    test('deleteExpired: удаляет архив старше autoDeleteDays', () async {
      final now = DateTime.now();

      // Старый архив — должен удалиться.
      await storage.save(item(
        id: 40,
        scheduledAt: now,
        isArchived: true,
        archivedAt: now.subtract(const Duration(days: 30)),
      ));
      // Свежий архив — должен остаться.
      await storage.save(item(
        id: 41,
        scheduledAt: now,
        isArchived: true,
        archivedAt: now.subtract(const Duration(hours: 1)),
      ));

      await storage.deleteExpired();

      expect(storage.getById(40), isNull);
      expect(storage.getById(41), isNotNull);
    });

    test('delete: удаляет запись', () async {
      final now = DateTime.now();
      await storage.save(item(id: 50, scheduledAt: now));

      await storage.delete(50);

      expect(storage.getById(50), isNull);
    });

    test('refreshIfDirty: после сброса dirty-флага бокс перечитывается',
        () async {
      final now = DateTime.now();
      await storage.save(item(id: 60, scheduledAt: now));

      // Имитируем запись фонового isolate: dirty-флаг + правка
      // напрямую в файле бокса (в фоне box открыт в другом isolate).
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(NotificationStorage.dirtyFlagKey, '100500');

      final rawBox = await Hive.openBox<String>('notifications');
      final current = NotificationItem.fromMap(
        jsonDecode(rawBox.get('60')!) as Map<String, dynamic>,
      );
      await rawBox.put(
        '60',
        jsonEncode(current.copyWith(title: 'Из фона').toMap()),
      );
      await rawBox.close();

      await storage.refreshIfDirty();

      expect(storage.getById(60)!.title, 'Из фона');
    });

    test('refreshIfDirty: без dirty-флага бокс не трогается', () async {
      final now = DateTime.now();
      await storage.save(item(id: 70, scheduledAt: now));

      // Не должно бросить исключений и потерять данные.
      await storage.refreshIfDirty();

      expect(storage.getById(70), isNotNull);
    });
  });

  group('RepeatScheduler', () {
    final start = DateTime(2026, 1, 1, 10);
    test('первый повтор считается от срока, а не от создания', () {
      final reminder = item(id: 9, scheduledAt: start, repeatIntervalMinutes: 3);
      final before = start.subtract(const Duration(hours: 2));
      final after = start.add(const Duration(hours: 2));
      expect(RepeatScheduler.firstReminder(reminder, before),
          start.add(const Duration(minutes: 3)));
      expect(RepeatScheduler.firstReminder(reminder, after),
          after.add(const Duration(minutes: 3)));
    });

    test('разовый спам не забирает основной показ в фоновый Dart', () async {
      final reminder = item(id: 9, scheduledAt: start, repeatIntervalMinutes: 1);
      expect(await RepeatScheduler.scheduleFire(
        reminder, exact: true, language: 'ru',
      ), isFalse);
    });

    test('повторы продолжаются после первого часа', () {
      for (final minutes in [1, 3, 5, 10, 1440]) {
        final shown = start.add(const Duration(hours: 2));
        expect(RepeatScheduler.nextReminder(shown, minutes),
            shown.add(Duration(minutes: minutes)));
      }
    });

    test('отметка относится только к текущему срабатыванию', () async {
      final prefs = await SharedPreferences.getInstance();
      await storage
          .save(item(id: 1, scheduledAt: start, repeatIntervalMinutes: 1));
      await prefs.setInt('read_occurrence_1', 42);
      await RepeatScheduler.applyReadActions(storage);
      expect(storage.getById(1)!.isRead, isFalse);
      await prefs.setInt('read_occurrence_1', start.millisecondsSinceEpoch);
      await RepeatScheduler.applyReadActions(storage);
      expect(storage.getById(1)!.isArchived, isTrue);
      expect(storage.getById(1)!.isRead, isTrue);
      expect(prefs.containsKey('read_occurrence_1'), isFalse);
    });

    test('повтор сохраняет канал, запись птицы и рисунок основного сигнала',
        () async {
      const sound = 'android.resource://com.notificationmanager.notification_manager'
          '/raw/secretary_bird_1';
      final reminder = item(id: 7, scheduledAt: start, repeatIntervalMinutes: 1)
          .copyWith(
        soundName: sound,
        soundType: 'bird',
        vibrationPatternName: 'triple',
        vibrationAmplitude: 170,
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      late Map<String, dynamic> state;
      messenger.setMockMethodCallHandler(reminderAlarm, (call) async {
        if (call.method == 'prepareChannel') return true;
        expect(call.method, 'schedule');
        state = jsonDecode(call.arguments as String) as Map<String, dynamic>;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(reminderAlarm, null));
      final primary = await prepareReminderDetails(
        amplitude: reminder.vibrationAmplitude,
        soundName: reminder.soundName,
        soundType: reminder.soundType,
        vibrationEnabled: reminder.vibrationEnabled,
        vibrationPattern: reminder.vibrationPattern,
        patternName: reminder.vibrationPatternName,
      );
      await RepeatScheduler.scheduleNext(reminder, exact: true, language: 'ru');
      expect(state['soundName'], sound);
      expect(state['channelId'], primary.channelId);
      expect(state['timings'], primary.vibrationPattern);
      expect(state['amplitude'], 170);
    });

    test('один повтор и отмена без затрагивания регулярного расписания',
        () async {
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final prefs = await SharedPreferences.getInstance();
      messenger.setMockMethodCallHandler(reminderAlarm, (call) async {
        calls.add(call);
        if (call.method == 'schedule') {
          await prefs.setString('repeat_scheduler_5', call.arguments as String);
        } else if (call.method == 'read') {
          await prefs.remove('repeat_scheduler_5');
          await prefs.setInt('read_occurrence_5', call.arguments['occurrence']);
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(
          reminderAlarm, null));
      final reminder = item(
              id: 5,
              scheduledAt: start,
              repeatIntervalMinutes: 3,
              repeatType: RepeatType.daily)
          .copyWith(autoReplanOnShow: true);
      await storage.save(reminder);
      await RepeatScheduler.scheduleNext(reminder, exact: true, language: 'ru');
      expect(calls.single.method, 'schedule');
      final state = jsonDecode(calls.single.arguments as String);
      expect(state['id'], 5);
      expect(state['exact'], isTrue);
      expect(state['repeatIntervalMinutes'], 3);
      expect(state['nextAt'], greaterThan(start.millisecondsSinceEpoch));
      expect(state['unreadLabel'], 'Не прочитано');
      expect(state['readLabel'], 'Прочитано');
      expect(state['channelId'], startsWith('reminder_v2_'));
      calls.clear();
      final action =
          RepeatScheduler.actions(start.millisecondsSinceEpoch, 'ru').single;
      expect(action.title, 'Прочитано');
      await RepeatScheduler.handleAction(NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotificationAction,
        id: 5,
        actionId: action.id,
      ));
      expect(calls.single.method, 'read');
      expect(calls.single.arguments, {
        'id': 5,
        'occurrence': start.millisecondsSinceEpoch,
      });
      await RepeatScheduler.applyReadActions(storage);
      expect(storage.getById(5)!.isArchived, isFalse);
      expect(prefs.containsKey('repeat_scheduler_5'), isFalse);
    });

    test('старая кнопка не отменяет новый повтор', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          'repeat_scheduler_1', jsonEncode({'startedAt': 123}));
      await RepeatScheduler.handleAction(const NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotificationAction,
        id: 1,
        actionId: 'read_42',
      ));
      expect(prefs.containsKey('repeat_scheduler_1'), isTrue);
      expect(prefs.containsKey('read_occurrence_1'), isFalse);
    });
  });
}
