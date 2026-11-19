import 'package:hive_flutter/hive_flutter.dart';
import 'package:secretary_bird/utils/app_theme_config.dart';
import 'package:secretary_bird/utils/app_language_config.dart';

class SettingsStorage {
  static const String _boxName = 'settings';
  static const String _exactAlarmKey = 'use_exact_alarm';
  static const String _themeColorKey = 'theme_color';
  static const String _languageKey = 'app_language';

  static SettingsStorage? _instance;

  Box? get box => _instance?._box;

  static Future<SettingsStorage> getInstance() async {
    if (_instance == null) {
      _instance = SettingsStorage._internal();
      await _instance!._init();
    }
    return _instance!;
  }

  /// Сбрасывает singleton (только для тестов).
  static void resetForTest() {
    _instance = null;
  }

  Box? _box;

  SettingsStorage._internal();

  Future<void> _init() async {
    _box = await Hive.openBox(_boxName);
  }

  /// По умолчанию — неточный режим: работает всегда, без разрешений.
  bool get useExactAlarm =>
      _box?.get(_exactAlarmKey, defaultValue: false) ?? false;

  Future<void> setUseExactAlarm(bool value) async {
    await _box?.put(_exactAlarmKey, value);
  }

  /// Цветовая тема: по умолчанию — синяя
  AppThemeColor get themeColor {
    final name = _box?.get(_themeColorKey, defaultValue: 'blue') ?? 'blue';
    return AppThemeColor.values.firstWhere(
      (e) => e.name == name,
      orElse: () => AppThemeColor.blue,
    );
  }

  Future<void> setThemeColor(AppThemeColor value) async {
    await _box?.put(_themeColorKey, value.name);
  }

  /// Язык приложения: по умолчанию — английский
  AppLanguage get language {
    final name = _box?.get(_languageKey, defaultValue: 'en') ?? 'en';
    return AppLanguage.values.firstWhere(
      (e) => e.name == name,
      orElse: () => AppLanguage.en,
    );
  }

  Future<void> setLanguage(AppLanguage value) async {
    await _box?.put(_languageKey, value.name);
  }
}
