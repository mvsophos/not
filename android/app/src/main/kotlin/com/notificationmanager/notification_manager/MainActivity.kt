package com.notificationmanager.notification_manager

import android.app.Activity
import android.content.Intent
import android.media.RingtoneManager
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val soundRequest = 4819
    private var pendingSound: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "secretary_bird/sound")
            .setMethodCallHandler { call, result ->
                val value = call.arguments as? String
                val current = if (value == null || value == "default") {
                    RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                } else Uri.parse(value)
                when (call.method) {
                    "birdSounds" -> result.success(birdSounds())
                    "title" -> result.success(soundTitle(current))
                    "pick" -> pickSound(current, result)
                    else -> result.notImplemented()
                }
            }
    }

    // Use resource names so an app update can renumber resource IDs safely.
    @Suppress("DiscouragedApi")
    private fun birdSounds(): Map<String, String> {
        val sounds = mutableMapOf<String, String>()
        for (index in 1..4) {
            val name = "secretary_bird_$index"
            if (resources.getIdentifier(name, "raw", packageName) != 0) {
                sounds[index.toString()] = "android.resource://$packageName/raw/$name"
            }
        }
        return sounds
    }

    private fun soundTitle(uri: Uri): String? = runCatching {
        RingtoneManager.getRingtone(this, uri)?.getTitle(this)
    }.getOrNull()

    @Suppress("DEPRECATION")
    private fun pickSound(current: Uri, result: MethodChannel.Result) {
        if (pendingSound != null) {
            result.error("busy", "Sound picker already open", null)
            return
        }
        val picker = Intent(RingtoneManager.ACTION_RINGTONE_PICKER).apply {
            putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_NOTIFICATION)
            putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, true)
            putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, false)
            putExtra(RingtoneManager.EXTRA_RINGTONE_EXISTING_URI, current)
        }
        pendingSound = result
        try {
            startActivityForResult(picker, soundRequest)
        } catch (e: RuntimeException) {
            pendingSound = null
            result.error("picker", e.message, null)
        }
    }

    @Deprecated("FlutterActivity forwards activity results through this callback")
    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != soundRequest || pendingSound == null) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingSound ?: return
        pendingSound = null
        val uri = data?.getParcelableExtra<Uri>(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
        when {
            resultCode != Activity.RESULT_OK || uri == null -> result.success(null)
            RingtoneManager.isDefault(uri) -> result.success(mapOf("uri" to "default"))
            uri.scheme == "content" -> result.success(
                mapOf("uri" to uri.toString(), "title" to soundTitle(uri))
            )
            else -> result.error("unsupported", "Expected a content URI", null)
        }
    }
}
