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

  test('сила вибрации сохраняется, старые записи используют системную', () {
    final changed = sample().copyWith(vibrationAmplitude: 170);
    final map = changed.toMap();
    expect(NotificationItem.fromMap(map).vibrationAmplitude, 170);
    expect(changed.copyWith(title: 'Новое').vibrationAmplitude, 170);
    map.remove('vibrationAmplitude');
    expect(NotificationItem.fromMap(map).vibrationAmplitude, 0);
  });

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

  group('nextScheduledDate', () {
    NotificationItem withRepeat(
      RepeatType type, {
      RepeatUnit unit = RepeatUnit.weeks,
      int value = 1,
      DateTime? scheduledAt,
    }) {
      return NotificationItem(
        id: 1,
        title: '',
        body: '',
        scheduledAt: scheduledAt ?? DateTime(2026, 1, 1, 10, 0),
        repeatType: type,
        customRepeatUnit: unit,
        customRepeatValue: value,
        createdAt: DateTime(2026, 1, 1),
      );
    }

    test('none: дата не меняется', () {
      final it = withRepeat(RepeatType.none,
          scheduledAt: DateTime(2026, 5, 10, 12, 0));
      expect(it.nextScheduledDate(), DateTime(2026, 5, 10, 12, 0));
    });

    test('daily: +1 день, weekly: +7 дней', () {
      final it = withRepeat(RepeatType.daily,
          scheduledAt: DateTime(2026, 5, 10, 12, 0));
      expect(it.nextScheduledDate(), DateTime(2026, 5, 11, 12, 0));

      final weekly = withRepeat(RepeatType.weekly,
          scheduledAt: DateTime(2026, 5, 10, 12, 0));
      expect(weekly.nextScheduledDate(), DateTime(2026, 5, 17, 12, 0));
    });

    test('monthly: перенос на последний день короткого месяца', () {
      // 31 января + 1 месяц -> 28 февраля (2026 не високосный).
      final it = withRepeat(RepeatType.monthly,
          scheduledAt: DateTime(2026, 1, 31, 9, 0));
      expect(it.nextScheduledDate(), DateTime(2026, 2, 28, 9, 0));
    });

    test('monthly: обычный месяц переносится без изменений', () {
      final it = withRepeat(RepeatType.monthly,
          scheduledAt: DateTime(2026, 3, 15, 9, 0));
      expect(it.nextScheduledDate(), DateTime(2026, 4, 15, 9, 0));
    });

    test('custom: дни, недели и месяцы', () {
      final base = DateTime(2026, 1, 1, 8, 0);

      final days = withRepeat(RepeatType.custom,
          unit: RepeatUnit.days, value: 3, scheduledAt: base);
      expect(days.nextScheduledDate(), DateTime(2026, 1, 4, 8, 0));

      final weeks = withRepeat(RepeatType.custom,
          unit: RepeatUnit.weeks, value: 2, scheduledAt: base);
      expect(weeks.nextScheduledDate(), DateTime(2026, 1, 15, 8, 0));

      final months = withRepeat(RepeatType.custom,
          unit: RepeatUnit.months, value: 2, scheduledAt: base);
      expect(months.nextScheduledDate(), DateTime(2026, 3, 1, 8, 0));
    });

    test('custom: значение ограничивается диапазоном 1..365', () {
      final it = withRepeat(RepeatType.custom,
          unit: RepeatUnit.days, value: 100000);
      // 100000 дней -> clamp(365) дней.
      expect(
        it.nextScheduledDate().difference(it.scheduledAt),
        const Duration(days: 365),
      );
    });
  });
}
