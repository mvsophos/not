import 'package:hive_flutter/hive_flutter.dart';
import 'package:secretary_bird/utils/app_theme_config.dart';

class SettingsStorage {
  static const String _boxName = 'settings';
  static const String _exactAlarmKey = 'use_exact_alarm';
  static const String _themeColorKey = 'theme_color';

  Box<dynamic>? _box;

  Future<void> init() async {
    _box = await Hive.openBox<dynamic>(_boxName);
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
}
