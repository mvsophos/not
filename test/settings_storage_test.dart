import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:secretary_bird/storage/settings_storage.dart';
import 'package:secretary_bird/utils/app_language_config.dart';
import 'package:secretary_bird/utils/app_theme_config.dart';

void main() {
  // Hive нельзя открывать дважды в рамках одного процесса,
  // поэтому весь сценарий "сохранил -> перезапустил -> прочитал"
  // имитируется на одном боксе: запись, сброс singleton и повторное чтение.
  TestWidgetsFlutterBinding.ensureInitialized();

  late final Directory tempDir;
  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('hive_settings_test');
    Hive.init(tempDir.path);
  });

  Future<void> freshStart() async {
    await Hive.deleteBoxFromDisk('settings');
    SettingsStorage.resetForTest();
    await Hive.close();
  }

  Future<void> reopenBox() async {
    SettingsStorage.resetForTest();
    await Hive.close();
  }

  tearDownAll(() async {
    await Hive.deleteBoxFromDisk('settings');
    await tempDir.delete(recursive: true);
  });

  test('настройки сохраняются в Hive и читаются после перезапуска', () async {
    await freshStart();
    final storage = await SettingsStorage.getInstance();

    await storage.setLanguage(AppLanguage.ru);
    await storage.setThemeColor(AppThemeColor.dark);
    await storage.setUseExactAlarm(true);

    // Имитируем перезапуск: сбрасываем singleton, чтобы
    // следующий getInstance() снова открыл бокс с диска.
    await reopenBox();

    final restored = await SettingsStorage.getInstance();

    expect(restored.language, AppLanguage.ru);
    expect(restored.themeColor, AppThemeColor.dark);
    expect(restored.useExactAlarm, isTrue);
  });

  test('значения по умолчанию — en / blue / false', () async {
    await freshStart();

    final storage = await SettingsStorage.getInstance();

    expect(storage.language, AppLanguage.en);
    expect(storage.themeColor, AppThemeColor.blue);
    expect(storage.useExactAlarm, isFalse);
  });
}
