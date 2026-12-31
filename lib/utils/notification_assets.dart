class NotificationSounds {
  static bool isBird(String value) => RegExp(
        r'^android\.resource://com\.notificationmanager\.notification_manager/raw/secretary_bird_[1-4]$',
      ).hasMatch(value);

  // Старые версии сохраняли названия пресетов и пути к заглушкам.
  static String resolve(String value) {
    if (isBird(value)) return value;
    final uri = Uri.tryParse(value);
    return uri != null && uri.scheme == 'content' && uri.host.isNotEmpty
        ? value
        : 'default';
  }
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
