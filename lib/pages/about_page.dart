import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:secretary_bird/services/notification_service.dart';

class AboutPage extends StatefulWidget {
  final VoidCallback onThemeChanged;
  final bool isDark;
  const AboutPage({
    super.key,
    required this.onThemeChanged,
    required this.isDark,
  });

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  final NotificationService _service = NotificationService();

  Future<void> _toggleExactAlarm(bool value) async {
    if (value) {
      final granted = await _service.requestExactAlarmsPermission();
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
    await _service.settings.setUseExactAlarm(value);
    await _service.rescheduleAll();
    if (mounted) setState(() {});
  }

  void _toggleTheme() {
    widget.onThemeChanged();
  }

  @override
  Widget build(BuildContext context) {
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
            value: _service.settings.useExactAlarm,
            onChanged: _toggleExactAlarm,
          ),
          const Divider(),
          SwitchListTile(
            secondary: Icon(
              widget.isDark ? Icons.dark_mode : Icons.light_mode,
            ),
            title: Text(context.tr('about_dark_theme')),
            subtitle: Text(
              widget.isDark
                  ? context.tr('about_dark_on')
                  : context.tr('about_dark_off'),
            ),
            value: widget.isDark,
            onChanged: (_) => _toggleTheme(),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.language),
            title: Text(context.tr('about_language')),
            subtitle: Text(
              context.locale.languageCode == 'ru' ? 'Русский' : 'English',
            ),
            trailing: TextButton(
              onPressed: () {
                final newLang =
                    context.locale.languageCode == 'ru' ? 'en' : 'ru';
                context.setLocale(Locale(newLang));
              },
              child: Text(
                context.locale.languageCode == 'ru' ? 'English' : 'Русский',
              ),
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
}
