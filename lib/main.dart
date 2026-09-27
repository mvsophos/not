import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:secretary_bird/pages/home_page.dart';
import 'package:secretary_bird/storage/settings_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();

  // Читаем тему до инициализации Hive
  final settings = SettingsStorage();
  await settings.init();
  final useDark = settings.brightness == Brightness.dark;

  await EasyLocalization.ensureInitialized();
  runApp(EasyLocalization(
    supportedLocales: const [Locale('en'), Locale('ru')],
    fallbackLocale: const Locale('en'),
    path: 'assets/lang',
    useOnlyLangCode: true,
    startLocale: const Locale('en'),
    child: MyApp(useDarkTheme: useDark),
  ));
}

class MyApp extends StatefulWidget {
  final bool useDarkTheme;
  const MyApp({super.key, required this.useDarkTheme});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late bool _useDark;

  @override
  void initState() {
    super.initState();
    _useDark = widget.useDarkTheme;
  }

  void _toggleTheme() {
    setState(() {
      _useDark = !_useDark;
    });
    SettingsStorage().setBrightness(_useDark ? Brightness.dark : Brightness.light);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: context.locale,
      supportedLocales: context.supportedLocales,
      localizationsDelegates: context.localizationDelegates,
      theme: ThemeData(
        colorSchemeSeed: Colors.blue,
        brightness: Brightness.light,
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.blue,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      themeMode: _useDark ? ThemeMode.dark : ThemeMode.light,
      home: HomePage(
        onThemeChanged: _toggleTheme,
        isDark: _useDark,
      ),
    );
  }
}
