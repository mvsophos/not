import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

/// Цветовая тема из JSON-файла
class ThemeColors {
  final Color primary;
  final Color onPrimary;
  final Color secondary;
  final Color onSecondary;
  final Color scaffold;
  final Color onScaffold;
  final Color surface;
  final Color onSurface;
  final Color card;
  final Color divider;
  final Color disabled;
  final Color error;
  final Color success;
  final Color toolbar;
  final Color toolbarTitle;
  final Color fab;
  final Color fabText;
  final Color checkbox;
  final Color checkboxOff;
  final Color slider;
  final Color snackbar;
  final Color snackbarText;
  final Color switchColor;
  final Color accent;
  final Color onAccent;
  final Color shownLight;
  final Color shownDark;

  ThemeColors({
    required this.primary,
    required this.onPrimary,
    required this.secondary,
    required this.onSecondary,
    required this.scaffold,
    required this.onScaffold,
    required this.surface,
    required this.onSurface,
    required this.card,
    required this.divider,
    required this.disabled,
    required this.error,
    required this.success,
    required this.toolbar,
    required this.toolbarTitle,
    required this.fab,
    required this.fabText,
    required this.checkbox,
    required this.checkboxOff,
    required this.slider,
    required this.snackbar,
    required this.snackbarText,
    required this.switchColor,
    required this.accent,
    required this.onAccent,
    required this.shownLight,
    required this.shownDark,
  });

  /// Создать ThemeData из цветов
  ThemeData toThemeData() {
    return ThemeData(
      colorSchemeSeed: primary,
      brightness: scaffold.computeLuminance() > 0.5
          ? Brightness.light
          : Brightness.dark,
      useMaterial3: true,
      scaffoldBackgroundColor: scaffold,
      cardColor: card,
      dividerColor: divider,
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: fab,
        foregroundColor: fabText,
      ),
      switchTheme: SwitchThemeData(
        // Thumb контрастный к track: при включении track окрашивается
        // в switchColor, а точка — в onPrimary; иначе цвета сливались
        // в один сплошной овал.
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return onPrimary;
          }
          return checkboxOff;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return switchColor;
          }
          return switchColor.withOpacity(0.3);
        }),
        trackOutlineColor: WidgetStateProperty.all(
          switchColor.withOpacity(0.5),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: slider,
        inactiveTrackColor: slider.withOpacity(0.3),
        thumbColor: slider,
        overlayColor: slider.withOpacity(0.2),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return checkbox;
          }
          return null;
        }),
        checkColor: WidgetStateProperty.all(checkboxOff),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: snackbar,
        contentTextStyle: TextStyle(color: snackbarText),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: toolbar,
        foregroundColor: toolbarTitle,
        elevation: 0,
      ),
    );
  }

  /// Парсинг из JSON
  factory ThemeColors.fromJson(Map<String, dynamic> json) {
    return ThemeColors(
      primary: _parseColor(json['primary'] as String),
      onPrimary: _parseColor(json['onPrimary'] as String),
      secondary: _parseColor(json['secondary'] as String),
      onSecondary: _parseColor(json['onSecondary'] as String),
      scaffold: _parseColor(json['scaffold'] as String),
      onScaffold: _parseColor(json['onScaffold'] as String),
      surface: _parseColor(json['surface'] as String),
      onSurface: _parseColor(json['onSurface'] as String),
      card: _parseColor(json['card'] as String),
      divider: _parseColor(json['divider'] as String),
      disabled: _parseColor(json['disabled'] as String),
      error: _parseColor(json['error'] as String),
      success: _parseColor(json['success'] as String),
      toolbar: _parseColor(json['toolbar'] as String),
      toolbarTitle: _parseColor(json['toolbarTitle'] as String),
      fab: _parseColor(json['fab'] as String),
      fabText: _parseColor(json['fabText'] as String),
      checkbox: _parseColor(json['checkbox'] as String),
      checkboxOff: _parseColor(json['checkboxOff'] as String),
      slider: _parseColor(json['slider'] as String),
      snackbar: _parseColor(json['snackbar'] as String),
      snackbarText: _parseColor(json['snackbarText'] as String),
      switchColor: _parseColor(json['switch'] as String),
      accent: _parseColor(json['accent'] as String),
      onAccent: _parseColor(json['onAccent'] as String),
      shownLight: _parseColor(json['shownLight'] as String),
      shownDark: _parseColor(json['shownDark'] as String),
    );
  }

  /// Парсинг hex-цвета (#RRGGBB или #RGB)
  static Color _parseColor(String hex) {
    hex = hex.replaceAll('#', '');
    if (hex.length == 3) {
      hex = hex.split('').map((c) => c * 2).join();
    }
    return Color(int.parse(hex, radix: 16) | 0xFF000000);
  }
}

/// Загрузчик тем из JSON-файла
class ThemeLoader {
  static const String _themesPath = 'assets/lang/themes.json';

  static Map<String, ThemeColors>? _cachedThemes;

  /// Загрузить все темы из JSON
  static Future<Map<String, ThemeColors>> loadAll() async {
    if (_cachedThemes != null) return _cachedThemes!;

    final raw = await rootBundle.loadString(_themesPath);
    final json = jsonDecode(raw) as Map<String, dynamic>;

    _cachedThemes = {};
    for (final entry in json.entries) {
      final name = entry.key;
      final colorsJson = entry.value as Map<String, dynamic>;
      _cachedThemes![name] = ThemeColors.fromJson(colorsJson);
    }

    return _cachedThemes!;
  }

  /// Загрузить конкретную тему
  static Future<ThemeColors> load(String name) async {
    final all = await loadAll();
    return all[name] ?? all['blue']!;
  }

  /// Получить все доступные имена тем
  static Future<List<String>> getThemeNames() async {
    final all = await loadAll();
    return all.keys.toList();
  }
}
