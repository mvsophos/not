import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:reminder_alarm/reminder_alarm.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'package:secretary_bird/utils/notification_assets.dart';

Future<bool> supportsNotificationAmplitude() async {
  try {
    return await reminderAlarm.invokeMethod<bool>('supportsAmplitude') ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

/// Канал с заданной амплитудой нужно создать до регистрации уведомления.
Future<AndroidNotificationDetails> prepareReminderDetails({
  required int amplitude,
  required String soundName,
  required String soundType,
  required bool vibrationEnabled,
  required List<int> vibrationPattern,
  required String patternName,
  List<AndroidNotificationAction>? actions,
}) async {
  AndroidNotificationDetails build(int strength) => reminderDetails(
        soundName: soundName,
        soundType: soundType,
        vibrationEnabled: vibrationEnabled,
        vibrationPattern: vibrationPattern,
        patternName: patternName,
        amplitude: strength,
        actions: actions,
      );

  if (vibrationEnabled && amplitude > 0 && amplitude <= 255) {
    final details = build(amplitude);
    try {
      final ready = await reminderAlarm.invokeMethod<bool>('prepareChannel', {
        'channelId': details.channelId,
        'channelName': details.channelName,
        'soundName': NotificationSounds.resolve(soundName),
        'timings': details.vibrationPattern!.toList(),
        'amplitude': amplitude,
      });
      if (ready == true) return details;
    } on PlatformException {
      return build(0);
    } on MissingPluginException {
      return build(0);
    }
  }
  return build(0);
}

/// Android закрепляет вибрацию и звук за каналом при первом создании.
AndroidNotificationDetails reminderDetails({
  required String soundName,
  required String soundType,
  required bool vibrationEnabled,
  required List<int> vibrationPattern,
  required String patternName,
  List<AndroidNotificationAction>? actions,
  String? unreadLabel,
  int amplitude = 0,
}) {
  final pattern = vibrationEnabled
      ? VibrationPatterns.androidTimings(patternName, vibrationPattern)
      : null;
  final suffix = vibrationEnabled && amplitude > 0 ? '_a$amplitude' : '';
  final vibrationKey = pattern?.join('_') ?? 'off';
  final resolvedSound = NotificationSounds.resolve(soundName);
  final soundKey = base64Url.encode(utf8.encode('$soundType/$resolvedSound'));
  final label = vibrationEnabled
      ? VibrationPatterns.getLabel(patternName)
      : 'Без вибрации';
  return AndroidNotificationDetails(
    'reminder_v2_$vibrationKey${suffix}_$soundKey',
    'Напоминания · $label',
    channelDescription: 'Канал для пользовательских напоминаний',
    importance: Importance.max,
    priority: Priority.high,
    icon: '@mipmap/ic_launcher',
    actions: actions,
    color: unreadLabel == null ? null : const Color(0xFFD32F2F),
    subText: unreadLabel,
    sound: resolvedSound == 'default'
        ? null
        : UriAndroidNotificationSound(resolvedSound),
    enableVibration: vibrationEnabled,
    vibrationPattern: pattern == null ? null : Int64List.fromList(pattern),
  );
}
