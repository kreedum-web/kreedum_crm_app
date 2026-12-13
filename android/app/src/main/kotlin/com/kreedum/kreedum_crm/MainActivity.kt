package com.kreedum.kreedum_crm

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var player: MediaPlayer? = null
    private val handler = Handler(Looper.getMainLooper())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createChannels(this)
    }

    // Flutter calls these through the "kreedum/alarm" channel (lib/services/task_alarm.dart).
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kreedum/alarm").setMethodCallHandler { call, result ->
            when (call.method) {
                "play" -> { play((call.argument<Int>("seconds") ?: 20).toLong()); result.success(null) }
                "stop" -> { stop(); result.success(null) }
                // Removes the "accept task" notification (pushes use tag "accept-<ticketId>", id 0).
                "cancel" -> {
                    val tag = call.argument<String>("tag")
                    val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                    if (tag != null) nm.cancel(tag, 0)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    // Plays the alarm sound on repeat for [seconds] (used when the app is open,
    // because then Android doesn't show/ring the push by itself).
    private fun play(seconds: Long) {
        stop()
        try {
            val uri = Uri.parse("android.resource://$packageName/${R.raw.task_alarm}")
            player = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                )
                setDataSource(this@MainActivity, uri)
                isLooping = true
                prepare()
                start()
            }
            handler.postDelayed({ stop() }, seconds * 1000)
        } catch (e: Exception) {
            // Fall back to the phone's own notification sound.
            RingtoneManager.getRingtone(this, RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION))?.play()
        }
    }

    private fun stop() {
        handler.removeCallbacksAndMessages(null)
        player?.let {
            try { if (it.isPlaying) it.stop() } catch (_: Exception) {}
            it.release()
        }
        player = null
    }

    override fun onDestroy() {
        stop()
        super.onDestroy()
    }

    companion object {
        // Android 8+: every notification belongs to a "channel". Sound and importance
        // are fixed when the channel is first created (changing them later needs a new id).
        fun createChannels(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

            nm.createNotificationChannel(
                NotificationChannel("crm_default", "General", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "Tickets, leave, attendance reminders"
                }
            )

            val sound = Uri.parse("android.resource://${context.packageName}/${R.raw.task_alarm}")
            nm.createNotificationChannel(
                NotificationChannel("task_alarm", "New task alarm", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "Rings until you accept a task assigned to you"
                    setSound(
                        sound,
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_ALARM) // loud, like an alarm clock
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build()
                    )
                    enableVibration(true)
                    vibrationPattern = longArrayOf(0, 600, 300, 600, 300, 600)
                    lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
                }
            )
        }
    }
}
