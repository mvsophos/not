import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secretary_bird/services/reminder_details.dart';

void main() {
  AndroidNotificationDetails details(
    String name, {
    bool enabled = true,
    List<int> saved = const [100, 500],
  }) {
    return reminderDetails(
      soundName: 'default',
      soundType: 'default',
      vibrationEnabled: enabled,
      vibrationPattern: saved,
      patternName: name,
    );
  }

  test('тройной сигнал начинается сразу и имеет три импульса', () {
    final triple = details('triple', saved: [100, 50, 100, 50, 100, 1000]);
    expect(triple.vibrationPattern, [0, 200, 200, 200, 200, 200]);
    expect(triple.channelId, isNot(details('double').channelId));
    expect(triple.channelId, details('triple').channelId);
  });

  test('отключение вибрации явно задано в отдельном канале', () {
    final silent = details('medium', enabled: false);
    expect(silent.enableVibration, isFalse);
    expect(silent.vibrationPattern, isNull);
    expect(silent.channelId, isNot(details('medium').channelId));
  });

  test('собственный рисунок начинается с импульса', () {
    final custom = details('custom', saved: [90, 300, 100]);
    expect(custom.vibrationPattern, [0, 90, 300, 100]);
    expect(custom.channelId, isNot(details('custom').channelId));
  });
}
