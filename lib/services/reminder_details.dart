import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'package:secretary_bird/utils/notification_assets.dart';

/// Android закрепляет вибрацию и звук за каналом при первом создании.
AndroidNotificationDetails reminderDetails({
  required String soundName,
  required String soundType,
  required bool vibrationEnabled,
  required List<int> vibrationPattern,
  required String patternName,
  List<AndroidNotificationAction>? actions,
  String? unreadLabel,
}) {
  final pattern = vibrationEnabled
      ? VibrationPatterns.androidTimings(patternName, vibrationPattern)
      : null;
  final vibrationKey = pattern?.join('_') ?? 'off';
  final soundKey = base64Url.encode(utf8.encode('$soundType/$soundName'));
  final label = vibrationEnabled
      ? VibrationPatterns.getLabel(patternName)
      : 'Без вибрации';
  return AndroidNotificationDetails(
    'reminder_v2_${vibrationKey}_$soundKey',
    'Напоминания · $label',
    channelDescription: 'Канал для пользовательских напоминаний',
    importance: Importance.max,
    priority: Priority.high,
    icon: '@mipmap/ic_launcher',
    actions: actions,
    color: unreadLabel == null ? null : const Color(0xFFD32F2F),
    subText: unreadLabel,
    sound: soundName == 'default' ? null : UriAndroidNotificationSound(soundName),
    enableVibration: vibrationEnabled,
    vibrationPattern: pattern == null ? null : Int64List.fromList(pattern),
  );
}
