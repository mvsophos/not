import 'package:flutter/material.dart';
import 'package:secretary_bird/utils/theme_loader.dart';

/// Конфигурация цветовой темы приложения
enum AppThemeColor {
  blue,    // Синяя (default)
  dark,    // Тёмно-серая
  orange,  // Оранжевая
}

/// Центральный источник цветовых тем
class AppThemeConfig {
  static Map<String, ThemeColors>? _cachedThemes;

  /// Загрузить все темы (кэшируется)
  static Future<Map<String, ThemeColors>> loadAllThemes() async {
    if (_cachedThemes != null) return _cachedThemes!;
    _cachedThemes = await ThemeLoader.loadAll();
    return _cachedThemes!;
  }

  /// Получить ThemeColors для конкретной темы
  static Future<ThemeColors> getColors(AppThemeColor theme) async {
    final all = await loadAllThemes();
    return all[theme.name] ?? all['blue']!;
  }

  /// Получить ThemeData для конкретной темы
  static Future<ThemeData> getTheme(AppThemeColor theme) async {
    final colors = await getColors(theme);
    return colors.toThemeData();
  }

  /// Иконка для отображения текущей темы
  static IconData getIcon(AppThemeColor theme) {
    switch (theme) {
      case AppThemeColor.blue:
        return Icons.palette;
      case AppThemeColor.dark:
        return Icons.dark_mode;
      case AppThemeColor.orange:
        return Icons.wb_sunny_outlined;
    }
  }

  /// Следующая тема по кругу
  static AppThemeColor next(AppThemeColor current) {
    switch (current) {
      case AppThemeColor.blue:
        return AppThemeColor.dark;
      case AppThemeColor.dark:
        return AppThemeColor.orange;
      case AppThemeColor.orange:
        return AppThemeColor.blue;
    }
  }

  /// Название для отображения
  static String getName(AppThemeColor theme) {
    switch (theme) {
      case AppThemeColor.blue:
        return 'Blue';
      case AppThemeColor.dark:
        return 'Dark';
      case AppThemeColor.orange:
        return 'Orange';
    }
  }
}
