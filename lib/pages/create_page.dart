import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:secretary_bird/models/notification_item.dart';
import 'package:secretary_bird/services/notification_service.dart';
import 'package:secretary_bird/services/reminder_details.dart';
import 'package:secretary_bird/utils/app_constants.dart';
import 'package:secretary_bird/utils/notification_assets.dart';

class CreatePage extends StatefulWidget {
  final NotificationItem? initialItem;
  const CreatePage({super.key, this.initialItem});

  @override
  State<CreatePage> createState() => _CreatePageState();
}

class _CreatePageState extends State<CreatePage> {
  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();

  DateTime _selectedDate = DateTime.now();
  TimeOfDay _selectedTime = TimeOfDay.now();

  // Тип повтора
  RepeatType _repeatType = RepeatType.none;
  RepeatUnit _customRepeatUnit = RepeatUnit.weeks;
  int _customRepeatValue = 1;

  // Интервал спама (каждые N минут)
  bool _spamEnabled = false;
  double _spamInterval = 5.0;

  // Перепланировать сразу при срабатывании (для повторяющихся)
  bool _autoReplanOnShow = false;

  // Звук
  String _selectedSound = 'default';
  // ignore: unused_field
  String _soundType = 'default';
  bool _useCustomSound = false;
  String? _customSound;

  // Вибрация
  bool _vibrationEnabled = true;
  bool _canSetAmplitude = false;
  int _vibrationAmplitude = 0;
  static const _strengths = {
    0: 'vibration_system',
    85: 'vibration_soft',
    170: 'vibration_moderate',
    255: 'vibration_strong',
  };
  String _vibrationPatternName = 'medium';
  bool _useCustomVibration = false;
  final _customVibrationController = TextEditingController(text: '100,500');

  late final NotificationService _service;

  @override
  void initState() {
    super.initState();
    _initService();
    supportsNotificationAmplitude().then((supported) {
      if (mounted && supported) setState(() => _canSetAmplitude = true);
    });
    // Предзаполняем форму при редактировании
    if (widget.initialItem != null) {
      final item = widget.initialItem!;
      _titleController.text = item.title;
      _bodyController.text = item.body;
      _selectedDate = DateTime(
        item.scheduledAt.year,
        item.scheduledAt.month,
        item.scheduledAt.day,
      );
      _selectedTime = TimeOfDay(
        hour: item.scheduledAt.hour,
        minute: item.scheduledAt.minute,
      );
      _repeatType = item.repeatType;
      _customRepeatUnit = item.customRepeatUnit;
      _customRepeatValue = item.customRepeatValue;
      _spamEnabled = item.hasSpam;
      if (item.hasSpam) _spamInterval = item.repeatIntervalMinutes.toDouble();
      _autoReplanOnShow = item.autoReplanOnShow;
      _selectedSound = item.soundName;
      _soundType = item.soundType;
      _vibrationEnabled = item.vibrationEnabled;
      if (_strengths.containsKey(item.vibrationAmplitude)) {
        _vibrationAmplitude = item.vibrationAmplitude;
      }
      _useCustomVibration = item.vibrationPatternName == 'custom';
      if (!_useCustomVibration) {
        _vibrationPatternName = item.vibrationPatternName;
      }
      _customVibrationController.text = item.vibrationPattern.join(',');
    }
  }

  Future<void> _initService() async {
    _service = await NotificationService.getInstance();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    _customVibrationController.dispose();
    super.dispose();
  }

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
      _showError(context.tr('create_error_future'));
      return;
    }

    // Определяем звук
    String soundName;
    String soundType;
    if (_useCustomSound && _customSound != null) {
      soundName = _customSound!;
      soundType = 'custom';
    } else {
      soundName = _selectedSound;
      soundType = _selectedSound == 'default' ? 'default' : 'built_in';
    }

    // Определяем вибрацию
    List<int> vibrationPattern;
    String vibrationPatternName;
    if (_useCustomVibration) {
      try {
        vibrationPattern = _customVibrationController.text
            .split(',')
            .map((e) => int.tryParse(e.trim()) ?? 0)
            .where((e) => e > 0)
            .toList();
        if (vibrationPattern.isEmpty) {
          vibrationPattern = const [100, 500];
        }
      } catch (_) {
        vibrationPattern = const [100, 500];
      }
      vibrationPatternName = 'custom';
    } else {
      vibrationPattern = VibrationPatterns.getPattern(_vibrationPatternName);
      vibrationPatternName = _vibrationPatternName;
    }

    try {
      if (widget.initialItem != null) {
        // Редактирование: обновляем существующее уведомление на месте,
        // сохраняя его id и статусы. Старая версия не удаляется заранее.
        final updated = widget.initialItem!.copyWith(
          title: _titleController.text.trim().isEmpty
              ? AppConstants.defaultNotificationTitle
              : _titleController.text.trim(),
          body: _bodyController.text.trim(),
          scheduledAt: scheduled,
          repeatType: _repeatType,
          customRepeatUnit: _customRepeatUnit,
          customRepeatValue: _customRepeatValue,
          repeatIntervalMinutes:
              _spamEnabled ? _spamInterval.toInt().clamp(1, 1440) : 0,
          autoReplanOnShow: _repeatType != RepeatType.none && _autoReplanOnShow,
          soundName: soundName,
          soundType: soundType,
          vibrationEnabled: _vibrationEnabled,
          vibrationAmplitude: _vibrationAmplitude,
          vibrationPatternName: vibrationPatternName,
          vibrationPattern: vibrationPattern,
        );

        await _service.updateNotification(updated);
      } else {
        await _service.createNotification(
          title: _titleController.text.trim().isEmpty
              ? AppConstants.defaultNotificationTitle
              : _titleController.text.trim(),
          body: _bodyController.text.trim(),
          scheduledAt: scheduled,
          repeatType: _repeatType,
          customRepeatUnit: _customRepeatUnit,
          customRepeatValue: _customRepeatValue,
          repeatIntervalMinutes:
              _spamEnabled ? _spamInterval.toInt().clamp(1, 1440) : 0,
          autoReplanOnShow: _repeatType != RepeatType.none && _autoReplanOnShow,
          soundName: soundName,
          soundType: soundType,
          vibrationEnabled: _vibrationEnabled,
          vibrationAmplitude: _vibrationAmplitude,
          vibrationPatternName: vibrationPatternName,
          vibrationPattern: vibrationPattern,
        );
      }

      if (mounted) {
        Navigator.pop(context, true);
        _showSuccess(context.tr('create_success'));
      }
    } catch (e) {
      _showError(
          context.tr('create_error_generic', namedArgs: {'e': e.toString()}));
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
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            Navigator.pop(context);
          },
        ),
        title: Text(widget.initialItem != null
            ? context.tr('create_edit_title')
            : context.tr('create_title')),
        actions: [
          IconButton(
            icon: const Icon(Icons.check, color: Colors.blue),
            onPressed: _save,
            tooltip: context.tr('create_save'),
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
                labelText: context.tr('create_name_label'),
                hintText: context.tr('create_name_hint'),
                prefixIcon: const Icon(Icons.title),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            // Текст уведомления
            TextField(
              controller: _bodyController,
              decoration: InputDecoration(
                labelText: context.tr('create_body_label'),
                hintText: context.tr('create_body_hint'),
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
                decoration: InputDecoration(
                  labelText: context.tr('create_date_label'),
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
                decoration: InputDecoration(
                  labelText: context.tr('create_time_label'),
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

            // Повтор и спам
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Тип повтора
                    Row(
                      children: [
                        Icon(
                          Icons.schedule,
                          color: _repeatType != RepeatType.none
                              ? Colors.blue
                              : Colors.grey,
                          size: 28,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.tr('create_repeat_title'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                              Text(
                                context.tr('create_repeat_desc'),
                                style: const TextStyle(
                                    fontSize: 12, color: Colors.grey),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: _repeatType != RepeatType.none,
                          onChanged: (val) {
                            setState(() {
                              _repeatType =
                                  val ? RepeatType.weekly : RepeatType.none;
                            });
                          },
                        ),
                      ],
                    ),
                    if (_repeatType != RepeatType.none) ...[
                      const SizedBox(height: 16),
                      DropdownButtonFormField<RepeatType>(
                        value: _repeatType,
                        decoration: InputDecoration(
                          labelText: context.tr('create_repeat_type'),
                          border: OutlineInputBorder(),
                        ),
                        items: RepeatType.values
                            .where((e) => e != RepeatType.none)
                            .map((type) {
                          return DropdownMenuItem(
                            value: type,
                            child:
                                Text(context.tr('create_repeat_${type.name}')),
                          );
                        }).toList(),
                        onChanged: (val) {
                          setState(() => _repeatType = val!);
                        },
                      ),
                      if (_repeatType == RepeatType.custom) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  labelText: context.tr('create_repeat_value'),
                                  border: OutlineInputBorder(),
                                ),
                                onChanged: (val) {
                                  _customRepeatValue = int.tryParse(val) ?? 1;
                                  setState(() {});
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: DropdownButtonFormField<RepeatUnit>(
                                value: _customRepeatUnit,
                                decoration: InputDecoration(
                                  labelText: context.tr('create_repeat_unit'),
                                  border: OutlineInputBorder(),
                                ),
                                items: RepeatUnit.values.map((unit) {
                                  return DropdownMenuItem(
                                    value: unit,
                                    child: Text(
                                        context.tr('create_unit_${unit.name}')),
                                  );
                                }).toList(),
                                onChanged: (val) {
                                  setState(() => _customRepeatUnit = val!);
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 8),
                      // Автоперепланирование при срабатывании
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _autoReplanOnShow,
                        onChanged: (val) {
                          setState(() => _autoReplanOnShow = val ?? false);
                        },
                        title: Text(context.tr('create_autoreplan_title')),
                        subtitle: Text(
                          context.tr('create_autoreplan_desc'),
                          style:
                              const TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ),
                    ],
                    const Divider(),
                    // Спам
                    Row(
                      children: [
                        Icon(
                          Icons.campaign,
                          color: _spamEnabled ? Colors.red : Colors.grey,
                          size: 28,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.tr('create_spam_title'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                              Text(
                                context.tr('create_spam_desc'),
                                style: const TextStyle(
                                    fontSize: 12, color: Colors.grey),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: _spamEnabled,
                          onChanged: (val) {
                            setState(() => _spamEnabled = val);
                          },
                        ),
                      ],
                    ),
                    if (_spamEnabled) ...[
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final minutes in [1, 3, 5, 10])
                            ChoiceChip(
                              label: Text(context.tr('create_interval_minutes',
                                  namedArgs: {'n': minutes.toString()})),
                              selected: _spamInterval == minutes,
                              onSelected: (_) => setState(() {
                                _spamInterval = minutes.toDouble();
                              }),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Icon(Icons.timer, size: 20),
                          const SizedBox(width: 8),
                          Text(context.tr('create_repeat_every')),
                          Expanded(
                            child: Slider(
                              value: _spamInterval,
                              min: 1,
                              max: 1440,
                              divisions: 1439,
                              label: context.tr('create_interval_minutes',
                                  namedArgs: {
                                    'n': _spamInterval.toInt().toString()
                                  }),
                              onChanged: (val) {
                                setState(() => _spamInterval = val);
                              },
                            ),
                          ),
                          Text(context.tr('create_interval_minutes',
                              namedArgs: {
                                'n': _spamInterval.toInt().toString()
                              })),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Звук
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.notifications_active,
                          color: Colors.blue[700],
                          size: 28,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          context.tr('create_sound_title'),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: _selectedSound,
                      decoration: InputDecoration(
                        labelText: context.tr('create_builtin_sound'),
                        border: OutlineInputBorder(),
                      ),
                      items: NotificationSounds.builtIn.entries.map((e) {
                        return DropdownMenuItem(
                          value: e.value,
                          child: Text(context.tr(e.key)),
                        );
                      }).toList(),
                      onChanged: (val) {
                        setState(() {
                          _selectedSound = val!;
                          // ignore: unused_local_variable
                          _soundType = 'built_in';
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Checkbox(
                          value: _useCustomSound,
                          onChanged: (val) {
                            setState(() {
                              _useCustomSound = val!;
                              if (!_useCustomSound) {
                                _customSound = null;
                              }
                            });
                          },
                        ),
                        Text(context.tr('create_custom_sound')),
                      ],
                    ),
                    if (_useCustomSound)
                      DropdownButtonFormField<String>(
                        value: _customSound,
                        decoration: InputDecoration(
                          labelText: context.tr('create_select_file'),
                          border: OutlineInputBorder(),
                        ),
                        items: NotificationSounds.custom.entries.map((e) {
                          return DropdownMenuItem(
                            value: e.value,
                            child: Text(context.tr(e.key)),
                          );
                        }).toList(),
                        onChanged: (val) => setState(() => _customSound = val),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Вибрация
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.vibration,
                          color: Colors.purple[700],
                          size: 28,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          context.tr('create_vibration_title'),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      title: Text(context.tr('create_enable_vibration')),
                      value: _vibrationEnabled,
                      onChanged: (val) {
                        setState(() => _vibrationEnabled = val);
                      },
                    ),
                    if (_vibrationEnabled) ...[
                      if (_canSetAmplitude) ...[
                        const SizedBox(height: 8),
                        DropdownButtonFormField<int>(
                          value: _vibrationAmplitude,
                          decoration: InputDecoration(
                            labelText: context.tr('vibration_strength'),
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            for (final entry in _strengths.entries)
                              DropdownMenuItem(
                                value: entry.key,
                                child: Text(context.tr(entry.value)),
                              ),
                          ],
                          onChanged: (value) => setState(() {
                            _vibrationAmplitude = value ?? 0;
                          }),
                        ),
                      ],
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        value: _useCustomVibration ? null : _vibrationPatternName,
                        decoration: InputDecoration(
                          labelText: context.tr('create_vibration_pattern'),
                          border: OutlineInputBorder(),
                        ),
                        items: VibrationPatterns.presets.keys.map((key) {
                          return DropdownMenuItem(
                            value: key,
                            child: Text(context.tr('vibration_${key}')),
                          );
                        }).toList(),
                        onChanged: (val) {
                          setState(() {
                            _vibrationPatternName = val!;
                            _useCustomVibration = false;
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Checkbox(
                            value: _useCustomVibration,
                            onChanged: (val) {
                              setState(() {
                                _useCustomVibration = val!;
                                if (!_useCustomVibration) {
                                  _customVibrationController.text = '100,500';
                                }
                              });
                            },
                          ),
                          Text(context.tr('create_custom_pattern')),
                        ],
                      ),
                      if (_useCustomVibration)
                        TextField(
                          controller: _customVibrationController,
                          decoration: InputDecoration(
                            labelText: context.tr('create_pattern_format'),
                            hintText: context.tr('create_pattern_hint'),
                            border: OutlineInputBorder(),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Кнопка сохранения
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: ElevatedButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.add_alarm),
                  label: Text(context.tr('create_button')),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
