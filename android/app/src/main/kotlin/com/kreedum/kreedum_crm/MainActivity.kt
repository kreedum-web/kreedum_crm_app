package com.kreedum.kreedum_crm

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.provider.ContactsContract
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    // Set when the app was opened from the alarm notification (tap or ACCEPT).
    private var pendingLaunch: Map<String, Any>? = null
    // Waiting for the contact picker (Flutter: lib/services/contact_picker.dart).
    private var pickResult: MethodChannel.Result? = null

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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kreedum/contacts").setMethodCallHandler { call, result ->
            if (call.method == "pick") pickContact(result) else result.notImplemented()
        }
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

    // The phone's own contact picker. No contacts permission is needed: Android
    // gives us access to just the one contact the person taps.
    private fun pickContact(result: MethodChannel.Result) {
        if (pickResult != null) {
            result.error("busy", "Contact picker already open", null)
            return
        }
        pickResult = result
        try {
            startActivityForResult(Intent(Intent.ACTION_PICK, ContactsContract.CommonDataKinds.Phone.CONTENT_URI), PICK_CONTACT)
        } catch (e: Exception) {
            pickResult = null
            result.error("no_app", "No contacts app found", null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PICK_CONTACT) return
        val result = pickResult ?: return
        pickResult = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        try {
            val cursor = contentResolver.query(
                uri,
                arrayOf(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME, ContactsContract.CommonDataKinds.Phone.NUMBER),
                null, null, null
            )
            var picked: Map<String, String?>? = null
            if (cursor != null) {
                try {
                    if (cursor.moveToFirst()) {
                        picked = mapOf("name" to cursor.getString(0), "phone" to cursor.getString(1))
                    }
                } finally {
                    cursor.close()
                }
            }
            result.success(picked)
        } catch (e: Exception) {
            result.success(null)
        }
    }

    companion object {
        private const val PICK_CONTACT = 4711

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
