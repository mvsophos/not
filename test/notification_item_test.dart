// Тесты модели уведомления: сериализация и копирование.
//
// Widget-тест загрузки приложения удалён: easy_localization загружает
// ассеты через rootBundle, который в fake-async окружении flutter test
// не завершается, что делало тест нестабильным ещё до этих правок.

import 'package:flutter_test/flutter_test.dart';
import 'package:secretary_bird/models/notification_item.dart';

void main() {
  final createdAt = DateTime(2026, 1, 10, 12, 0);

  NotificationItem sample({bool autoReplan = false}) => NotificationItem(
        id: 42,
        title: 'Тест',
        body: 'Тело',
        scheduledAt: DateTime(2026, 2, 1, 9, 30),
        repeatType: RepeatType.weekly,
        customRepeatUnit: RepeatUnit.days,
        customRepeatValue: 3,
        repeatIntervalMinutes: 15,
        autoReplanOnShow: autoReplan,
        isShown: true,
        isRead: false,
        createdAt: createdAt,
        lastShownAt: createdAt,
        soundName: 'bell',
        soundType: 'built_in',
        vibrationEnabled: false,
        vibrationPatternName: 'short',
        vibrationPattern: const [100, 500],
      );

  test('toMap/fromMap: круговая сериализация сохраняет все поля', () {
    final restored = NotificationItem.fromMap(sample().toMap());

    expect(restored.id, 42);
    expect(restored.title, 'Тест');
    expect(restored.body, 'Тело');
    expect(restored.scheduledAt, DateTime(2026, 2, 1, 9, 30));
    expect(restored.repeatType, RepeatType.weekly);
    expect(restored.customRepeatUnit, RepeatUnit.days);
    expect(restored.customRepeatValue, 3);
    expect(restored.repeatIntervalMinutes, 15);
    expect(restored.autoReplanOnShow, isFalse);
    expect(restored.isShown, isTrue);
    expect(restored.isRead, isFalse);
    expect(restored.createdAt, createdAt);
    expect(restored.soundName, 'bell');
    expect(restored.soundType, 'built_in');
    expect(restored.vibrationEnabled, isFalse);
    expect(restored.vibrationPattern, const [100, 500]);
  });

  test('autoReplanOnShow сериализуется (true и false)', () {
    expect(NotificationItem.fromMap(sample().toMap()).autoReplanOnShow,
        isFalse);
    expect(
        NotificationItem.fromMap(sample(autoReplan: true).toMap())
            .autoReplanOnShow,
        isTrue);
  });

  test('fromMap: старые записи без autoReplanOnShow читаются как false', () {
    final map = sample().toMap()..remove('autoReplanOnShow');
    expect(NotificationItem.fromMap(map).autoReplanOnShow, isFalse);
  });

  test('copyWith: id и статусы сохраняются, поля меняются', () {
    final updated = sample().copyWith(
      title: 'Новое',
      scheduledAt: DateTime(2026, 3, 1, 8, 0),
      autoReplanOnShow: true,
      repeatIntervalMinutes: 30,
    );

    expect(updated.id, 42);
    expect(updated.title, 'Новое');
    expect(updated.scheduledAt, DateTime(2026, 3, 1, 8, 0));
    expect(updated.autoReplanOnShow, isTrue);
    expect(updated.repeatIntervalMinutes, 30);
    // Неизменённые поля наследуются.
    expect(updated.createdAt, createdAt);
    expect(updated.repeatType, RepeatType.weekly);
  });
}
