package com.kreedum.kreedum_crm

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    // Set when the app was opened from the alarm notification (tap or ACCEPT).
    private var pendingLaunch: Map<String, Any>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createChannels(this)
        readAlarmIntent(intent)
    }

    // App already open and the alarm notification was tapped.
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        readAlarmIntent(intent)
        pendingLaunch?.let {
            pendingLaunch = null
            channel?.invokeMethod("alarmTapped", it)
        }
    }

    private fun readAlarmIntent(intent: Intent?) {
        val tag = intent?.getStringExtra(TaskAlarmNotifier.EXTRA_TAG) ?: return
        val launch = mutableMapOf<String, Any>(
            "tag" to tag,
            "accept" to intent.getBooleanExtra(TaskAlarmNotifier.EXTRA_ACCEPT, false),
        )
        intent.getStringExtra(TaskAlarmNotifier.EXTRA_TICKET)?.let { launch["ticketId"] = it }
        intent.getStringExtra(TaskAlarmNotifier.EXTRA_RING)?.let { launch["ringId"] = it }
        pendingLaunch = launch
        intent.removeExtra(TaskAlarmNotifier.EXTRA_TAG)
    }

    // Flutter talks to this through the "kreedum/alarm" channel (lib/services/task_alarm.dart).
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kreedum/alarm").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    // Removes a ringing notification (stops the sound), by its tag.
                    "cancel" -> {
                        call.argument<String>("tag")?.let { TaskAlarmNotifier.cancelTag(this@MainActivity, it) }
                        result.success(null)
                    }
                    // Flutter asks once at start: "was I opened from an alarm?"
                    "takeLaunch" -> {
                        result.success(pendingLaunch)
                        pendingLaunch = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    companion object {
        // Android 8+: every notification belongs to a "channel".
        fun createChannels(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.createNotificationChannel(
                NotificationChannel("crm_default", "General", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "Tickets, leave, attendance reminders"
                }
            )
            TaskAlarmNotifier.createChannel(context)
        }
    }
}
