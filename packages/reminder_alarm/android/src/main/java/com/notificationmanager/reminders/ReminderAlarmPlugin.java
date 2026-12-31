package com.notificationmanager.reminders;

import android.content.Context;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodChannel;
import org.json.JSONObject;

public final class ReminderAlarmPlugin implements FlutterPlugin {
    private MethodChannel channel;

    @Override public void onAttachedToEngine(FlutterPluginBinding binding) {
        Context context = binding.getApplicationContext();
        channel = new MethodChannel(binding.getBinaryMessenger(), "secretary_bird/reminder_alarm");
        channel.setMethodCallHandler((call, result) -> {
            try {
                switch (call.method) {
                    case "supportsAmplitude":
                        result.success(VibrationChannels.supported(context));
                        return;
                    case "prepareChannel":
                        result.success(VibrationChannels.prepare(context,
                            new JSONObject((java.util.Map<?, ?>) call.arguments)));
                        return;
                    case "restore":
                        ReminderReceiver.restore(context);
                        break;
                    case "schedule":
                        ReminderReceiver.schedule(context, new JSONObject((String) call.arguments));
                        break;
                    case "cancel":
                        ReminderReceiver.cancel(context, (Integer) call.arguments);
                        break;
                    case "read":
                        Number occurrence = call.argument("occurrence");
                        ReminderReceiver.read(context, call.<Integer>argument("id"), occurrence.longValue());
                        break;
                    default:
                        result.notImplemented();
                        return;
                }
                result.success(null);
            } catch (Exception e) {
                result.error("reminder_alarm", e.toString(), null);
            }
        });
    }

    @Override public void onDetachedFromEngine(FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
    }
}
