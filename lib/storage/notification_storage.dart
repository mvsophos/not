import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:secretary_bird/models/notification_item.dart';
import 'package:secretary_bird/utils/app_constants.dart';

class NotificationStorage {
  static const String _boxName = 'notifications';

  /// Ключ SharedPreferences, в который фоновый isolate пишет штамп
  /// после изменения бокса. Основной isolate по нему понимает,
  /// что нужно перечитать данные с диска.
  static const String dirtyFlagKey = 'storage_dirty';

  Box<String>? _box;
  bool _isInitialized = false;
  String? _lastDirtyStamp;

  Future<void> init() async {
    _box = await Hive.openBox<String>(_boxName);
    _isInitialized = true;
  }

  Box<String>? get box => _box;

  /// Путь к файлу бокса — фоновый isolate открывает бокс
  /// по тому же пути (Hive.init требует директорию).
  String? get boxPath => _box?.path;

  bool get isInitialized => _isInitialized;

  /// Перечитывает бокс с диска, если фоновый isolate его менял.
  Future<void> refreshIfDirty() async {
    if (!_isInitialized || _box == null) return;

    final prefs = await SharedPreferences.getInstance();
    final stamp = prefs.getString(dirtyFlagKey);

    if (stamp == null || stamp == _lastDirtyStamp) return;

    _lastDirtyStamp = stamp;
    await _box!.close();
    _box = await Hive.openBox<String>(_boxName);
  }

  Future<void> save(NotificationItem item) async {
    if (!_isInitialized || _box == null) return;
    await _box!
        .put(item.id.toString(), jsonEncode(item.toMap())); // ключ—строка
  }

  Future<void> saveAll(List<NotificationItem> items) async {
    if (!_isInitialized || _box == null) return;

    final entries = <String, String>{
      for (final item in items) item.id.toString(): jsonEncode(item.toMap()),
    };

    await _box!.putAll(entries);
  }

  NotificationItem? getById(int id) {
    if (!_isInitialized || _box == null) return null;
    final raw = _box!.get(id.toString());
    if (raw == null) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return NotificationItem.fromMap(map);
    } catch (_) {
      return null;
    }
  }

  List<NotificationItem> getAll() {
    if (!_isInitialized || _box == null) return [];
    final items = <NotificationItem>[];
    for (final key in _box!.keys) {
      final raw = _box!.get(key.toString());
      if (raw != null) {
        try {
          final map = jsonDecode(raw) as Map<String, dynamic>;
          items.add(NotificationItem.fromMap(map));
        } catch (_) {
          // Skip corrupted entries
        }
      }
    }
    items.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    return items;
  }

  List<NotificationItem> getUpcoming() {
    return getAll().where((item) => !item.isArchived).toList();
  }

  /// Scheduled: время ещё не пришло, не прочитано, не в архиве
  List<NotificationItem> getScheduled() {
    final now = DateTime.now();
    return getAll().where((item) {
      return item.scheduledAt.isAfter(now) && !item.isRead && !item.isArchived;
    }).toList();
  }

  /// Shown: время пришло, не прочитано, не в архиве
  List<NotificationItem> getShown() {
    final now = DateTime.now();
    return getAll().where((item) {
      return (item.scheduledAt.isBefore(now) ||
              item.scheduledAt.isAtSameMomentAs(now)) &&
          !item.isRead &&
          !item.isArchived;
    }).toList();
  }

  /// Regular (повторяющиеся): не в архиве, не прочитано, с регулярным повтором
  List<NotificationItem> getRegular() {
    return getAll().where((item) {
      return !item.isArchived && !item.isRead && item.hasRepeat;
    }).toList();
  }

  /// One-time (одноразовые): не в архиве, не прочитано, без регулярного повтора
  List<NotificationItem> getOneTime() {
    return getAll().where((item) {
      return !item.isArchived && !item.isRead && !item.hasRepeat;
    }).toList();
  }

  List<NotificationItem> getArchived() {
    return getAll().where((item) => item.isArchived).toList();
  }

  /// Expired: в архиве и старше autoDeleteDays
  List<NotificationItem> getExpired() {
    final cutoff =
        DateTime.now().subtract(Duration(days: AppConstants.autoDeleteDays));
    return getAll().where((item) {
      return item.isArchived &&
          item.archivedAt != null &&
          item.archivedAt!.isBefore(cutoff);
    }).toList();
  }

  /// Метод очистки просроченных
  Future<void> deleteExpired() async {
    final expired = getExpired();
    for (final item in expired) {
      await _box!.delete(item.id.toString());
    }
  }

  Future<void> archive(int id) async {
    if (!_isInitialized || _box == null) return;

    final item = getById(id);
    if (item == null) return;

    final updated = item.copyWith(
      isRead: true,
      isArchived: true,
      archivedAt: DateTime.now(),
    );

    await save(updated);
  }

  Future<void> markAsRead(int id) async {
    if (!_isInitialized || _box == null) return;
    final item = getById(id);
    if (item != null) {
      final updated = item.copyWith(
        isRead: true,
        lastShownAt: DateTime.now(),
      );
      await save(updated);
    }
  }

  Future<void> delete(int id) async {
    if (!_isInitialized || _box == null) return;
    await _box!.delete(id.toString());
  }

  Future<void> deleteAll() async {
    if (!_isInitialized || _box == null) return;
    await _box!.clear();
  }

  Future<void> updateLastShown(int id) async {
    if (!_isInitialized || _box == null) return;
    final item = getById(id);
    if (item != null) {
      final updated = item.copyWith(lastShownAt: DateTime.now());
      await save(updated);
    }
  }

  // ==================== СПАМ-КОПИИ ====================

  /// Получить все копии родителя (по parentNotificationId)
  List<NotificationItem> getCopiesByParent(int parentId) {
    return getAll()
        .where((item) => item.parentNotificationId == parentId)
        .toList();
  }

  /// Удалить все копии родителя
  Future<void> deleteCopiesByParent(int parentId) async {
    if (!_isInitialized || _box == null) return;
    final copies = getCopiesByParent(parentId);
    for (final item in copies) {
      await _box!.delete(item.id.toString());
    }
  }

  /// Получить все непрочитанные спам-уведомления (с parentNotificationId > 0)
  List<NotificationItem> getActiveSpamCopies() {
    return getAll().where((item) {
      return item.parentNotificationId > 0 &&
          !item.isArchived &&
          !item.isRead &&
          item.scheduledAt.isAfter(DateTime.now().subtract(const Duration(minutes: 5)));
    }).toList();
  }
}
