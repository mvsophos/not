import 'package:flutter/material.dart';

/// Типы языков приложения
enum AppLanguage {
  en, // English
  ru, // Русский
  fr, // Français
}

/// Центральный источник языковых тем
class AppLanguageConfig {
  /// Получить Locale для языка
  static Locale getLocale(AppLanguage lang) {
    switch (lang) {
      case AppLanguage.en:
        return const Locale('en');
      case AppLanguage.ru:
        return const Locale('ru');
      case AppLanguage.fr:
        return const Locale('fr');
    }
  }

  /// Название языка для отображения
  static String getName(AppLanguage lang) {
    switch (lang) {
      case AppLanguage.en:
        return 'English';
      case AppLanguage.ru:
        return 'Русский';
      case AppLanguage.fr:
        return 'Français';
    }
  }

  /// Флаг для отображения
  static String getFlag(AppLanguage lang) {
    switch (lang) {
      case AppLanguage.en:
        return '🇬🇧';
      case AppLanguage.ru:
        return '🇷🇺';
      case AppLanguage.fr:
        return '🇫🇷';
    }
  }

  /// Следующий язык по кругу
  static AppLanguage next(AppLanguage current) {
    switch (current) {
      case AppLanguage.en:
        return AppLanguage.ru;
      case AppLanguage.ru:
        return AppLanguage.fr;
      case AppLanguage.fr:
        return AppLanguage.en;
    }
  }

  /// Получить язык из Locale
  static AppLanguage fromLocale(Locale locale) {
    final langCode = locale.languageCode;
    if (langCode == 'ru') return AppLanguage.ru;
    if (langCode == 'fr') return AppLanguage.fr;
    return AppLanguage.en;
  }
}
