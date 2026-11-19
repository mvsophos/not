import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:secretary_bird/services/notification_service.dart';
import 'package:secretary_bird/storage/settings_storage.dart';
import 'package:secretary_bird/utils/app_theme_config.dart';
import 'package:secretary_bird/utils/app_language_config.dart';

class AboutPage extends StatefulWidget {
  final VoidCallback onThemeChanged;
  final Function(BuildContext) onLanguageChanged;
  final AppLanguage language;
  const AboutPage({
    super.key,
    required this.onThemeChanged,
    required this.onLanguageChanged,
    required this.language,
  });

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  NotificationService? _service;
  SettingsStorage? _settings;

  @override
  void initState() {
    super.initState();
    _initService();
  }

  Future<void> _initService() async {
    final settings = await SettingsStorage.getInstance();
    _settings = settings;
    _service = await NotificationService.getInstance(_settings);
    if (mounted) setState(() {});
  }

  Future<void> _toggleExactAlarm(bool value) async {
    if (_settings == null) return;
    if (value) {
      final granted = await _service!.requestExactAlarmsPermission();
      if (!granted) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr('about_exact_denied')),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }
    }
    await _settings!.setUseExactAlarm(value);
    await _service!.rescheduleAll();
    if (mounted) setState(() {});
  }

  void _cycleTheme() {
    widget.onThemeChanged();
  }

  void _cycleLanguage() {
    widget.onLanguageChanged(context);
  }

  @override
  Widget build(BuildContext context) {
    if (_service == null || _settings == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            Navigator.pop(context);
          },
        ),
        title: Text(context.tr('about_title')),
      ),
      body: ListView(
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.alarm),
            title: Text(context.tr('about_exact_alarm')),
            subtitle: Text(context.tr('about_exact_on')),
            value: _settings?.useExactAlarm ?? false,
            onChanged: _toggleExactAlarm,
          ),
          const Divider(),
          // Переключатель цветовой темы.
          // Подписан на AppThemeConfig.current, поэтому индикатор
          // обновляется сразу после переключения, а не остаётся
          // значением, полученным при открытии экрана.
          ValueListenableBuilder<AppThemeColor>(
            valueListenable: AppThemeConfig.current,
            builder: (context, themeColor, _) {
              return ListTile(
                leading: Icon(AppThemeConfig.getIcon(themeColor)),
                title: Text(context.tr('about_theme_color')),
                subtitle: Text(context.tr('about_theme_current', namedArgs: {
                  'name': AppThemeConfig.getName(themeColor),
                })),
                onTap: _cycleTheme,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Индикатор текущей темы
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _getThemeColor(themeColor),
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Стрелка для прокрутки
                    const Icon(Icons.chevron_right, color: Colors.grey),
                  ],
                ),
              );
            },
          ),
          // Подсказка о переключении
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(
              context.tr('about_theme_hint'),
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ),
          const Divider(),
          // Переключатель языка
          ListTile(
            leading: Text(AppLanguageConfig.getFlag(
                AppLanguageConfig.fromLocale(context.locale))),
            title: Text(context.tr('about_language')),
            subtitle: Text(AppLanguageConfig.getName(
                AppLanguageConfig.fromLocale(context.locale))),
            onTap: _cycleLanguage,
            trailing: const Icon(Icons.chevron_right, color: Colors.grey),
          ),
          // Подсказка о переключении
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(
              context.tr('about_language_hint'),
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.notifications),
            title: Text(context.tr('app_name')),
            subtitle: Text(context.tr('about_version')),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              context.tr('about_desc'),
              style: const TextStyle(color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }

  Color _getThemeColor(AppThemeColor theme) {
    switch (theme) {
      case AppThemeColor.blue:
        return Colors.blue;
      case AppThemeColor.dark:
        return Colors.grey[800]!;
      case AppThemeColor.orange:
        return Colors.orange;
    }
  }
}
