import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

class SettingsStorage {
  static const String _boxName = 'settings';
  static const String _exactAlarmKey = 'use_exact_alarm';
  static const String _darkThemeKey = 'use_dark_theme';

  Box<bool>? _box;

  Future<void> init() async {
    _box = await Hive.openBox<bool>(_boxName);
  }

  /// По умолчанию — неточный режим: работает всегда, без разрешений.
  bool get useExactAlarm =>
      _box?.get(_exactAlarmKey, defaultValue: false) ?? false;

  Future<void> setUseExactAlarm(bool value) async {
    await _box?.put(_exactAlarmKey, value);
  }

  /// Тема оформления: по умолчанию — светлая (false)
  Brightness get brightness =>
      _box?.get(_darkThemeKey, defaultValue: false) == true
          ? Brightness.dark
          : Brightness.light;

  Future<void> setBrightness(Brightness value) async {
    await _box?.put(_darkThemeKey, value == Brightness.dark);
  }
}
