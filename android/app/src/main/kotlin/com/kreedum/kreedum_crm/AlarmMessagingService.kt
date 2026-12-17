package com.kreedum.kreedum_crm

import com.google.firebase.messaging.RemoteMessage
import io.flutter.plugins.firebase.messaging.FlutterFirebaseMessagingService

/// Receives every push, even when the app is closed. For "accept this task"
/// and "ring" pushes it shows our own ringing notification (TaskAlarmNotifier). Everything
/// else is still handled by the Flutter Firebase plugin as before.
class AlarmMessagingService : FlutterFirebaseMessagingService() {
    override fun onCreate() {
        super.onCreate()
        // Make sure the sound channels exist even if the app wasn't opened since the update.
        MainActivity.createChannels(applicationContext)
    }

    override fun onMessageReceived(remoteMessage: RemoteMessage) {
        super.onMessageReceived(remoteMessage)
        val data = remoteMessage.data
        val type = data["type"] ?: ""
        if (type == "ticket_accept" || type == "ring") {
            TaskAlarmNotifier.show(applicationContext, data)
        }
        // Ticket news (silent "widget_refresh" push from the server): reload the home-screen widget.
        if (type == "widget_refresh" || type.startsWith("ticket_")) {
            TicketsWidget.refresh(applicationContext)
        }
    }
}
