import 'package:flutter/material.dart';
import 'package:notification_manager/services/notification_service.dart';

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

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
          const SnackBar(
            content: Text(
              'Разрешение на точные будильники не выдано. '
              'Оставляем неточный режим.',
            ),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: ListView(
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.alarm),
            title: const Text('Точные уведомления'),
            subtitle: const Text(
              'Включено: уведомление приходит секунда в секунду, '
              'но требует отдельного разрешения Android.\n\n'
              'Выключено (по умолчанию): уведомление может прийти '
              'с задержкой до нескольких минут, зато работает всегда.',
            ),
            value: _service.settings.useExactAlarm,
            onChanged: _toggleExactAlarm,
          ),
          const Divider(),
          const ListTile(
            leading: Icon(Icons.notifications),
            title: Text('Notification Manager'),
            subtitle: Text('Версия 1.0.0'),
          ),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Менеджер напоминаний с отслеживанием прочтения',
              style: TextStyle(color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }
}