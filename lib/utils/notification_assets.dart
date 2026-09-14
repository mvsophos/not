/// Справочники встроенных звуков и паттернов вибрации

class NotificationSounds {
  /// Встроенные звуки Android
  static const Map<String, String> builtIn = {
    'Стандартный': 'default',
    'Системный': '@android:ringtone/notification',
    'Sonic': 'sonic',
    'S Phone': 's_phone',
    'F Reel': 'f_reel',
    'Rush': 'rush',
    'Tidal Wave': 'tidal_wave',
  };

  /// Пользовательские звуки (путь относительно assets/)
  static const Map<String, String> custom = {
    'Bell': 'sounds/bell.ogg',
    'Alert': 'sounds/alert.ogg',
  };
}

class VibrationPatterns {
  /// Пресеты паттернов вибрации [включение_мс, выключение_мс, ...]
  static const Map<String, List<int>> presets = {
    'short': [100, 500],
    'medium': [200, 1000],
    'long': [500, 2000],
    'double': [100, 50, 100, 500],
    'triple': [100, 50, 100, 50, 100, 1000],
  };

  /// Получить паттерн по имени
  static List<int> getPattern(String name) {
    return presets[name] ?? presets['medium']!;
  }

  /// Получить красивое имя
  static String getLabel(String name) {
    final labels = {
      'short': 'Короткая',
      'medium': 'Средняя',
      'long': 'Длинная',
      'double': 'Двойная',
      'triple': 'Тройная',
      'custom': 'Кастомная',
    };
    return labels[name] ?? name;
  }
}
