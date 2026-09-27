import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:secretary_bird/pages/home_page.dart';
import 'package:secretary_bird/storage/settings_storage.dart';
import 'package:secretary_bird/utils/app_theme_config.dart';
import 'package:hive_flutter/hive_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();

  // Загружаем темы перед запуском
  await AppThemeConfig.loadAllThemes();

  final settings = SettingsStorage();
  await settings.init();
  final themeColor = settings.themeColor;

  await EasyLocalization.ensureInitialized();
  runApp(EasyLocalization(
    supportedLocales: const [Locale('en'), Locale('ru')],
    fallbackLocale: const Locale('en'),
    path: 'assets/lang',
    useOnlyLangCode: true,
    startLocale: const Locale('en'),
    child: MyApp(themeColor: themeColor),
  ));
}

class MyApp extends StatefulWidget {
  final AppThemeColor themeColor;
  const MyApp({super.key, required this.themeColor});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late AppThemeColor _themeColor;

  @override
  void initState() {
    super.initState();
    _themeColor = widget.themeColor;
  }

  void _cycleTheme() {
    setState(() {
      _themeColor = AppThemeConfig.next(_themeColor);
    });
    SettingsStorage().setThemeColor(_themeColor);
  }

  ThemeData? _cachedTheme;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Кэшируем тему, чтобы не перегружать каждый билд
    if (_cachedTheme == null) {
      AppThemeConfig.getTheme(_themeColor).then((theme) {
        if (mounted) {
          setState(() {
            _cachedTheme = theme;
          });
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cachedTheme == null) {
      return const MaterialApp(
        home: Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: context.locale,
      supportedLocales: context.supportedLocales,
      localizationsDelegates: context.localizationDelegates,
      theme: _cachedTheme!,
      home: HomePage(
        onThemeChanged: _cycleTheme,
        themeColor: _themeColor,
      ),
    );
  }
}
