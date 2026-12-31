package com.notificationmanager.reminders;

import android.Manifest;
import android.app.*;
import android.content.*;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.media.RingtoneManager;
import android.net.Uri;
import android.os.Build;
import android.util.Log;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

public final class ReminderReceiver extends BroadcastReceiver {
    private static final String TAG = "ReminderAlarm";
    private static final String FIRE = "secretary_bird.REPEAT";
    private static final String READ = "secretary_bird.READ";
    private static final int FLAGS = PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE;

    // SharedPreferences.getInstance() uses Android's legacy Flutter preference store.
    private static final String PREFIX = "flutter.repeat_scheduler_";
    private static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE);
    }

    private static PendingIntent intent(Context c, String action, int id, long occurrence) {
        Intent target = new Intent(c, ReminderReceiver.class).setAction(action)
            .putExtra("id", id).putExtra("occurrence", occurrence);
        if (READ.equals(action)) {
            target.setData(Uri.parse("secretary-bird://read/" + id + "/" + occurrence));
        }
        return PendingIntent.getBroadcast(c, id, target, FLAGS);
    }

    static void cancel(Context c, int id) {
        prefs(c).edit().remove(PREFIX + id).apply();
        c.getSystemService(AlarmManager.class).cancel(intent(c, FIRE, id, 0));
        Log.i(TAG, "Cancelled id=" + id);
    }

    static void read(Context c, int id, long occurrence) throws JSONException {
        String raw = prefs(c).getString(PREFIX + id, null);
        if (raw == null || new JSONObject(raw).getLong("startedAt") != occurrence) return;
        prefs(c).edit().putLong("flutter.read_occurrence_" + id, occurrence)
            .remove(PREFIX + id).apply();
        cancel(c, id);
        c.getSystemService(NotificationManager.class).cancel(id);
    }

    static void schedule(Context c, JSONObject state) throws JSONException {
        int id = state.getInt("id");
        long at = state.getLong("nextAt");
        AlarmManager alarms = c.getSystemService(AlarmManager.class);
        PendingIntent fire = intent(c, FIRE, id, state.getLong("startedAt"));
        boolean exact = state.optBoolean("exact") &&
            (Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms());
        if (exact) {
            try {
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, fire);
            } catch (SecurityException denied) {
                exact = false;
            }
        }
        if (!exact) alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, fire);
        prefs(c).edit().putString(PREFIX + id, state.toString()).apply();
        Log.i(TAG, "Scheduled id=" + id + " at=" + at + " exact=" + exact);
    }

    static void restore(Context c) {
        for (String key : prefs(c).getAll().keySet()) {
            if (!key.startsWith(PREFIX)) continue;
            try {
                JSONObject state = new JSONObject(prefs(c).getString(key, "{}"));
                if (state.has("nextAt")) schedule(c, state);
            } catch (Exception e) {
                Log.e(TAG, "Restore failed for " + key, e);
            }
        }
    }

    @Override public void onReceive(Context c, Intent event) {
        String action = event.getAction();
        if (Intent.ACTION_BOOT_COMPLETED.equals(action) || Intent.ACTION_MY_PACKAGE_REPLACED.equals(action)) {
            restore(c);
            return;
        }
        int id = event.getIntExtra("id", -1);
        long occurrence = event.getLongExtra("occurrence", -1);
        try {
            if (READ.equals(action)) {
                read(c, id, occurrence);
                return;
            }
            if (!FIRE.equals(action)) return;
            String raw = prefs(c).getString(PREFIX + id, null);
            if (raw == null) return;
            JSONObject state = new JSONObject(raw);
            if (state.getLong("startedAt") != occurrence) return;
            long now = System.currentTimeMillis();
            if (state.getLong("nextAt") > now) {
                schedule(c, state);
                return;
            }
            long minutes = state.getLong("repeatIntervalMinutes");
            if (minutes <= 0) return;
            state.put("nextAt", now + minutes * 60000L);
            state.put("count", state.optInt("count") + 1);
            schedule(c, state);
            show(c, id, state);
        } catch (Exception e) {
            Log.e(TAG, "Delivery failed id=" + id, e);
        }
    }

    private static void show(Context c, int id, JSONObject state) throws JSONException {
        NotificationManager manager = c.getSystemService(NotificationManager.class);
        if (!manager.areNotificationsEnabled() || (Build.VERSION.SDK_INT >= 33 &&
                c.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED)) {
            Log.w(TAG, "Notifications disabled id=" + id);
            return;
        }
        String channelId = state.getString("channelId");
        JSONArray timings = state.getJSONArray("timings");
        long[] vibration = new long[timings.length()];
        for (int i = 0; i < vibration.length; i++) vibration[i] = timings.getLong(i);
        Uri sound = "default".equals(state.getString("soundName"))
            ? RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            : Uri.parse(state.getString("soundName"));
        Notification.Builder builder;
        if (Build.VERSION.SDK_INT >= 26) {
            NotificationChannel channel = manager.getNotificationChannel(channelId);
            if (channel == null && state.optInt("amplitude") > 0 &&
                    VibrationChannels.prepare(c, state)) {
                channel = manager.getNotificationChannel(channelId);
            }
            if (channel == null) {
                channel = new NotificationChannel(channelId, state.getString("channelName"),
                    NotificationManager.IMPORTANCE_HIGH);
                channel.setSound(sound, Notification.AUDIO_ATTRIBUTES_DEFAULT);
                if (vibration.length > 0) channel.setVibrationPattern(vibration);
                channel.enableVibration(vibration.length > 0);
                manager.createNotificationChannel(channel);
            } else if (channel.getImportance() == NotificationManager.IMPORTANCE_NONE) {
                Log.w(TAG, "Channel disabled id=" + id);
                return;
            }
            builder = new Notification.Builder(c, channelId);
        } else {
            builder = new Notification.Builder(c).setPriority(Notification.PRIORITY_HIGH).setSound(sound);
            if (vibration.length > 0) builder.setVibrate(vibration);
        }
        Intent open = c.getPackageManager().getLaunchIntentForPackage(c.getPackageName());
        if (open != null) builder.setContentIntent(PendingIntent.getActivity(c, id, open, FLAGS));
        PendingIntent read = intent(c, READ, id, state.getLong("startedAt"));
        builder.setSmallIcon(c.getApplicationInfo().icon)
            .setContentTitle(state.getString("title")).setContentText(state.optString("body"))
            .setSubText(state.getString("unreadLabel") + " · " + state.getInt("count"))
            .setColor(Color.rgb(211, 47, 47))
            .setAutoCancel(true).setOnlyAlertOnce(false)
            .addAction(new Notification.Action.Builder(0, state.getString("readLabel"), read).build());
        // Dismiss only the tray entry, never the main scheduled alarm.
        Notification notification = builder.build();
        manager.cancel(id);
        manager.notify(id, notification);
        Log.i(TAG, "Posted id=" + id);
    }
}
