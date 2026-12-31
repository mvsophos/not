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
  // В интерфейсе сначала импульс, затем пауза (миллисекунды).
  static const Map<String, List<int>> presets = {
    'short': [120],
    'medium': [350],
    'long': [900],
    'double': [200, 200, 200],
    'triple': [200, 200, 200, 200, 200],
  };

  static List<int> androidTimings(String name, List<int> saved) {
    // Старые записи содержат прежние значения пресетов.
    final pulses = presets[name] ?? saved;
    // Android начинает с задержки перед первым импульсом.
    return [0, ...pulses];
  }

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
