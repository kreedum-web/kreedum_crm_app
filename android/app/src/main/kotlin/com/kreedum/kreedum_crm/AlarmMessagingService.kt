package com.kreedum.kreedum_crm

import com.google.firebase.messaging.RemoteMessage
import io.flutter.plugins.firebase.messaging.FlutterFirebaseMessagingService

/// Receives every push, even when the app is closed. For "accept this task"
/// and "ring" pushes it shows our own ringing notification (TaskAlarmNotifier). Everything
/// else is still handled by the Flutter Firebase plugin as before.
class AlarmMessagingService : FlutterFirebaseMessagingService() {
    override fun onMessageReceived(remoteMessage: RemoteMessage) {
        super.onMessageReceived(remoteMessage)
        val data = remoteMessage.data
        if (data["type"] == "ticket_accept" || data["type"] == "ring") {
            TaskAlarmNotifier.show(applicationContext, data)
        }
    }
}
