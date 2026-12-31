package com.notificationmanager.reminders;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.content.Context;
import android.media.RingtoneManager;
import android.net.Uri;
import android.os.Build;
import android.os.VibrationEffect;
import android.os.VibratorManager;
import android.util.Log;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

final class VibrationChannels {
    private VibrationChannels() {}

    static boolean supported(Context context) {
        if (Build.VERSION.SDK_INT < 35) return false;
        VibratorManager manager = context.getSystemService(VibratorManager.class);
        return manager != null && manager.getDefaultVibrator().hasAmplitudeControl();
    }

    static boolean prepare(Context context, JSONObject data) throws JSONException {
        if (Build.VERSION.SDK_INT < 35 || !supported(context)) return false;
        int strength = data.getInt("amplitude");
        JSONArray values = data.getJSONArray("timings");
        if (strength < 1 || strength > 255 || values.length() < 2) return false;

        NotificationManager manager = context.getSystemService(NotificationManager.class);
        String id = data.getString("channelId");
        // Preserve the user's channel settings on subsequent deliveries.
        if (manager.getNotificationChannel(id) != null) return true;

        long[] timings = new long[values.length()];
        int[] amplitudes = new int[values.length()];
        for (int i = 0; i < timings.length; i++) {
            timings[i] = values.getLong(i);
            amplitudes[i] = (i % 2 == 0) ? 0 : strength;
        }
        try {
            NotificationChannel channel = new NotificationChannel(id,
                data.getString("channelName"), NotificationManager.IMPORTANCE_HIGH);
            String sound = data.getString("soundName");
            Uri uri = "default".equals(sound)
                ? RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                : Uri.parse(sound);
            channel.setSound(uri, Notification.AUDIO_ATTRIBUTES_DEFAULT);
            channel.setVibrationEffect(VibrationEffect.createWaveform(timings, amplitudes, -1));
            manager.createNotificationChannel(channel);
            return true;
        } catch (RuntimeException | NoSuchMethodError error) {
            Log.w("ReminderAlarm", "Using standard vibration pattern", error);
            return false;
        }
    }
}
