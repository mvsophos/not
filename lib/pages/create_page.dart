import 'package:flutter/material.dart';
import 'package:notification_manager/services/notification_service.dart';
import 'package:notification_manager/utils/app_constants.dart';

class CreatePage extends StatefulWidget {
  const CreatePage({super.key});

  @override
  State<CreatePage> createState() => _CreatePageState();
}

class _CreatePageState extends State<CreatePage> {
  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();

  DateTime _selectedDate = DateTime.now();
  TimeOfDay _selectedTime = TimeOfDay.now();
  bool _repeatEnabled = false;
  double _repeatInterval = 5.0;

  final NotificationService _service = NotificationService();

  Future<void> _selectDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _selectTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked != null && picked != _selectedTime) {
      setState(() => _selectedTime = picked);
    }
  }

  Future<void> _save() async {
    final scheduled = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _selectedTime.hour,
      _selectedTime.minute,
    );

    if (scheduled.isBefore(DateTime.now())) {
      _showError('Выберите будущее время');
      return;
    }

    try {
      await _service.createNotification(
        title: _titleController.text.trim().isEmpty
            ? AppConstants.defaultNotificationTitle
            : _titleController.text.trim(),
        body: _bodyController.text.trim(),
        scheduledAt: scheduled,
        repeatEnabled: _repeatEnabled,
        repeatIntervalMinutes: _repeatEnabled
            ? _repeatInterval.toInt().clamp(1, 1440)
            : 1,
      );

      if (mounted) {
        Navigator.pop(context);
        _showSuccess('Уведомление создано');
      }
    } catch (e) {
      _showError('Ошибка: $e');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.green),
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Новое уведомление'),
        actions: [
          IconButton(
            icon: const Icon(Icons.check, color: Colors.white),
            onPressed: _save,
            tooltip: 'Сохранить',
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Название
            TextField(
              controller: _titleController,
              decoration: InputDecoration(
                labelText: 'Название',
                hintText: 'Например: Собрание (необязательно)',
                prefixIcon: const Icon(Icons.title),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            // Текст уведомления
            TextField(
              controller: _bodyController,
              decoration: InputDecoration(
                labelText: 'Текст уведомления',
                hintText: 'Текст, который будет внутри (необязательно)',
                prefixIcon: const Icon(Icons.description),
                border: const OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
            const SizedBox(height: 24),

            // Дата
            InkWell(
              onTap: _selectDate,
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Дата',
                  prefixIcon: Icon(Icons.calendar_today),
                  border: OutlineInputBorder(),
                ),
                child: Row(
                  children: [
                    Text(
                      '${_selectedDate.day.toString().padLeft(2, '0')}.'
                      '${_selectedDate.month.toString().padLeft(2, '0')}.'
                      '${_selectedDate.year}',
                    ),
                    const Spacer(),
                    const Icon(Icons.arrow_forward_ios, size: 16),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Время
            InkWell(
              onTap: _selectTime,
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Время',
                  prefixIcon: Icon(Icons.access_time),
                  border: OutlineInputBorder(),
                ),
                child: Row(
                  children: [
                    Text(_selectedTime.format(context)),
                    const Spacer(),
                    const Icon(Icons.arrow_forward_ios, size: 16),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Повтор
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.repeat,
                          color: _repeatEnabled ? Colors.green : Colors.grey,
                          size: 28,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Повторять, если не прочитано',
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                              const Text(
                                'Уведомление будет повторяться через указанный интервал',
                                style: TextStyle(fontSize: 12, color: Colors.grey),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: _repeatEnabled,
                          onChanged: (val) {
                            setState(() => _repeatEnabled = val);
                          },
                        ),
                      ],
                    ),
                    if (_repeatEnabled) ...[
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Icon(Icons.timer, size: 20),
                          const SizedBox(width: 8),
                          const Text('Каждые '),
                          Expanded(
                            child: Slider(
                              value: _repeatInterval,
                              min: 1,
                              max: 1440,
                              divisions: 1439,
                              label: '${_repeatInterval.toInt()} мин',
                              onChanged: (val) {
                                setState(() => _repeatInterval = val);
                              },
                            ),
                          ),
                          Text('${_repeatInterval.toInt()} мин'),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Кнопка сохранения
            ElevatedButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.add_alarm),
              label: const Text('Создать уведомление'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
