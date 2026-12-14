package com.kreedum.kreedum_crm

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build

/// The alarm notification: "accept this task" (type ticket_accept) and admin's
/// "ring" (type ring: ticket reminder, ring one person, ring everyone).
///
/// FLAG_INSISTENT makes Android repeat the sound over and over until the
/// notification is removed (Accept tapped, or the app opens the task). It can't
/// be swiped away. If someone silences it by pulling down the notification shade,
/// the server sends it again a few minutes later, until the task is accepted.
object TaskAlarmNotifier {
    // Android fixes a channel's sound the first time it's created. When the alarm
    // sound file changes, change this id (v3, v4…) so phones pick up the new sound.
    const val CHANNEL_ID = "task_alarm_v2"
    private val OLD_CHANNELS = listOf("task_alarm")

    const val EXTRA_TICKET = "kreedum_ticket_id"
    const val EXTRA_RING = "kreedum_ring_id"
    const val EXTRA_ACCEPT = "kreedum_accept"
    const val EXTRA_TAG = "kreedum_tag"

    fun tag(ticketId: String) = "accept-$ticketId"

    fun createChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        OLD_CHANNELS.forEach { nm.deleteNotificationChannel(it) }
        if (nm.getNotificationChannel(CHANNEL_ID) != null) return
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, "New task alarm", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Rings until you accept a task assigned to you"
                setSound(
                    soundUri(context),
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM) // loud, like an alarm clock
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                )
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 800, 400, 800, 400, 800)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                setBypassDnd(true) // only works if the person allows it in settings
            }
        )
    }

    // res/raw/task_alarm.(mp3|ogg|wav): your alarm sound.
    fun soundUri(context: Context): Uri = Uri.parse("android.resource://${context.packageName}/${R.raw.task_alarm}")

    fun show(context: Context, data: Map<String, String>) {
        val isRing = data["type"] == "ring"
        val ticketId = data["ticketId"]?.takeIf { it.isNotEmpty() }
        val ringId = data["ringId"]?.takeIf { it.isNotEmpty() }
        if (isRing && ringId == null) return
        if (!isRing && ticketId == null) return
        val tag = data["tag"]?.takeIf { it.isNotEmpty() } ?: if (isRing) "ring-$ringId" else "accept-$ticketId"
        createChannel(context)

        fun openIntent(accept: Boolean, requestCode: Int): PendingIntent {
            val intent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra(EXTRA_TICKET, ticketId)
                putExtra(EXTRA_RING, ringId)
                putExtra(EXTRA_ACCEPT, accept)
                putExtra(EXTRA_TAG, tag)
            }
            return PendingIntent.getActivity(
                context, requestCode, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }
        val base = (tag.hashCode() and 0x0fffffff) * 2

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setPriority(Notification.PRIORITY_MAX).setSound(soundUri(context))
        }
        val notification = builder
            .setSmallIcon(R.drawable.ic_stat_kreedum)
            .setColor(context.getColor(R.color.kreedum_blue))
            .setContentTitle(data["title"] ?: if (isRing) "Admin is calling you" else "New task: tap to accept")
            .setContentText(data["body"] ?: "")
            .setStyle(Notification.BigTextStyle().bigText(data["body"] ?: ""))
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true) // can't be swiped away
            .setAutoCancel(false)
            .setContentIntent(openIntent(false, base))
            .addAction(Notification.Action.Builder(null, if (isRing) "OK, SEEN" else "ACCEPT", openIntent(true, base + 1)).build())
            .build()
        notification.flags = notification.flags or Notification.FLAG_INSISTENT // repeat the sound

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(tag, 0, notification)
    }

    fun cancelTag(context: Context, tag: String) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(tag, 0)
    }
}
