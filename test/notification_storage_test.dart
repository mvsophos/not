import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:secretary_bird/models/notification_item.dart';
import 'package:secretary_bird/services/repeat_scheduler.dart';
import 'package:secretary_bird/storage/notification_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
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
      await storage.save(
          item(id: 10, scheduledAt: now.add(const Duration(hours: 1))));
      await storage.save(
          item(id: 11, scheduledAt: now.subtract(const Duration(hours: 1))));

      expect(storage.getScheduled().map((e) => e.id), [10]);
      expect(storage.getShown().map((e) => e.id), [11]);
    });

    test('getScheduled/getShown: прочитанное и архив не попадают', () async {
      final now = DateTime.now();

      await storage.save(
          item(id: 20, scheduledAt: now.add(const Duration(hours: 1)),
              isRead: true));
      await storage.save(
          item(id: 21, scheduledAt: now.subtract(const Duration(hours: 1)),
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

  group('RepeatScheduler: спам-окно', () {
    test('isSpamWindowExpired: окно 60 минут', () {
      final start = DateTime(2026, 1, 1, 10, 0);

      expect(
        RepeatScheduler.isSpamWindowExpired(
            start, start.add(const Duration(minutes: 59))),
        isFalse,
      );
      // Ровно 60 минут — окно истекло, спам прекращается.
      expect(
        RepeatScheduler.isSpamWindowExpired(
            start, start.add(const Duration(minutes: 60))),
        isTrue,
      );
      expect(
        RepeatScheduler.isSpamWindowExpired(
            start, start.add(const Duration(minutes: 120))),
        isTrue,
      );
    });

    test('isNextFireInsideWindow: показ внутри окна разрешён', () {
      final start = DateTime(2026, 1, 1, 10, 0);

      // +15, +45 минут — внутри окна.
      expect(
        RepeatScheduler.isNextFireInsideWindow(
            start, start.add(const Duration(minutes: 45))),
        isTrue,
      );
      // Ровно на границе (60 минут) и позже — уже вне окна.
      expect(
        RepeatScheduler.isNextFireInsideWindow(
            start, start.add(const Duration(minutes: 60))),
        isFalse,
      );
      expect(
        RepeatScheduler.isNextFireInsideWindow(
            start, start.add(const Duration(minutes: 75))),
        isFalse,
      );
    });
  });
}
