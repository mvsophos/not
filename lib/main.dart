import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:secretary_bird/pages/home_page.dart';
import 'package:secretary_bird/storage/settings_storage.dart';
import 'package:secretary_bird/utils/app_theme_config.dart';
import 'package:secretary_bird/utils/theme_loader.dart';
import 'package:secretary_bird/utils/app_language_config.dart';
import 'package:secretary_bird/widgets/splash_screen.dart';
import 'package:hive_flutter/hive_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: SplashScreen(),
  ));
  await Hive.initFlutter();

  // Загружаем темы и языки перед запуском
  await AppThemeConfig.loadAllThemes();

  final settings = await SettingsStorage.getInstance();
  final themeColor = settings.themeColor;
  final language = settings.language;

  await EasyLocalization.ensureInitialized();
  runApp(EasyLocalization(
    supportedLocales: const [Locale('en'), Locale('ru'), Locale('fr')],
    fallbackLocale: const Locale('en'),
    path: 'assets/lang',
    useOnlyLangCode: true,
    startLocale: AppLanguageConfig.getLocale(language),
    saveLocale:
        false, // Отключаем сохранение в SharedPreferences, всегда используем Hive
    child: MyApp(
      themeColor: themeColor,
      language: language,
    ),
  ));
}

class MyApp extends StatefulWidget {
  final AppThemeColor themeColor;
  final AppLanguage language;
  const MyApp({
    super.key,
    required this.themeColor,
    required this.language,
  });

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late AppThemeColor _themeColor;
  late AppLanguage _language;
  ThemeData? _theme;
  ThemeColors? _themeColors;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _themeColor = widget.themeColor;
    _language = widget.language;
    AppThemeConfig.current.value = _themeColor;

    // Темы загружены в main() до runApp(), поэтому берём цвета
    // из кэша синхронно: при старте не показываем экран-заглушку.
    _themeColors = AppThemeConfig.getColorsSync(_themeColor);
    _theme = _themeColors?.toThemeData();
    _loading = _theme == null;
    if (_loading) _loadTheme();

    // Надёжное восстановление языка: startLocale у EasyLocalization
    // работает не всегда, поэтому после первого кадра применяем локаль
    // из Hive явно. Hive — единственный источник истины для настроек.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context.setLocale(AppLanguageConfig.getLocale(_language));
      } catch (_) {
        // Провайдер EasyLocalization недоступен (например, в тестах) —
        // используем значение startLocale.
      }
    });
  }

  Future<void> _loadTheme() async {
    final theme = await AppThemeConfig.getTheme(_themeColor);
    final colors = await AppThemeConfig.getColors(_themeColor);
    if (mounted) {
      setState(() {
        _theme = theme;
        _themeColors = colors;
        _loading = false;
      });
    }
  }

  void _cycleTheme() async {
    final settings = await SettingsStorage.getInstance();
    final next = AppThemeConfig.next(_themeColor);

    // Индикаторы темы обновляем сразу, не дожидаясь загрузки ThemeData.
    AppThemeConfig.current.value = next;
    setState(() {
      _themeColor = next;
    });

    await settings.setThemeColor(next);
    await _loadTheme();
  }

  void _cycleLanguage(BuildContext context) async {
    final settings = await SettingsStorage.getInstance();
    setState(() {
      _language = AppLanguageConfig.next(_language);
    });
    await settings.setLanguage(_language);
    final locale = AppLanguageConfig.getLocale(_language);
    // Перезапускаем EasyLocalization с новым locale
    if (mounted) {
      context.setLocale(locale);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _theme == null || _themeColors == null) {
      return const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: SplashScreen(),
      );
    }

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: context.locale,
      supportedLocales: context.supportedLocales,
      localizationsDelegates: context.localizationDelegates,
      theme: _theme!,
      home: HomePage(
        onThemeChanged: _cycleTheme,
        onLanguageChanged: _cycleLanguage,
        themeColor: _themeColor,
        language: _language,
        themeColors: _themeColors!,
      ),
    );
  }
}
