package com.kreedum.kreedum_crm

import android.app.ActivityOptions
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/// Home-screen widget "My tickets": counts (open / overdue / to accept) and the
/// top 4 open tickets, urgent first, in their priority colours.
///
/// It loads GET /api/tickets/widget by itself, so it stays up to date even when
/// the app is closed. It reloads:
///   - when the app logs in or opens (Flutter calls "widgetSession" / "widgetRefresh"),
///   - when a ticket push arrives (AlarmMessagingService.kt),
///   - when the ⟳ button is tapped, and every 30 minutes (Android's own timer).
/// Tapping a ticket opens it in the app; tapping the header opens the app.
class TicketsWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        render(context) // show what we have straight away
        refresh(context) // then fetch fresh data
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_FILTER) {
            // Tapped Open / Overdue / To accept: show those tickets (no internet needed).
            prefs(context).edit().putString(KEY_FILTER, intent.getStringExtra("filter") ?: "all").apply()
            render(context)
        }
        if (intent.action == ACTION_REFRESH) {
            prefs(context).edit().putString(KEY_STATE, "loading").apply()
            render(context)
            refresh(context)
        }
    }

    companion object {
        const val ACTION_REFRESH = "com.kreedum.kreedum_crm.WIDGET_REFRESH"
        const val ACTION_FILTER = "com.kreedum.kreedum_crm.WIDGET_FILTER"
        private const val KEY_FILTER = "filter" // all | overdue | toAccept
        private const val PREFS = "kreedum_widget"
        private const val KEY_TOKEN = "token"
        private const val KEY_API = "api"
        private const val KEY_DATA = "data"
        private const val KEY_TIME = "time"
        private const val KEY_STATE = "state" // ok | loading | offline | locked | loggedOut

        private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

        /// Called by Flutter on login (token) and logout (null).
        fun setSession(context: Context, token: String?, apiUrl: String?) {
            val p = prefs(context).edit()
            if (token == null) {
                p.clear().putString(KEY_STATE, "loggedOut")
            } else {
                p.putString(KEY_TOKEN, token).putString(KEY_API, apiUrl)
            }
            p.apply()
            render(context)
            if (token != null) refresh(context)
        }

        private fun hasWidgets(context: Context): Boolean {
            val m = AppWidgetManager.getInstance(context)
            return m.getAppWidgetIds(ComponentName(context, TicketsWidget::class.java)).isNotEmpty()
        }

        /// Loads fresh data in the background, then redraws.
        fun refresh(context: Context) {
            val app = context.applicationContext
            if (!hasWidgets(app)) return // no widget on the home screen: nothing to do
            val token = prefs(app).getString(KEY_TOKEN, null)
            val api = prefs(app).getString(KEY_API, null)
            if (token == null || api == null) {
                prefs(app).edit().putString(KEY_STATE, "loggedOut").apply()
                render(app)
                return
            }
            Thread {
                var state = "ok"
                try {
                    val conn = URL("$api/tickets/widget").openConnection() as HttpURLConnection
                    conn.connectTimeout = 10000
                    conn.readTimeout = 10000
                    conn.setRequestProperty("Authorization", "Bearer $token")
                    val code = conn.responseCode
                    when (code) {
                        200 -> {
                            val body = conn.inputStream.bufferedReader().use { it.readText() }
                            prefs(app).edit()
                                .putString(KEY_DATA, body)
                                .putLong(KEY_TIME, System.currentTimeMillis())
                                .apply()
                        }
                        401, 403 -> {
                            state = "loggedOut"
                            prefs(app).edit().remove(KEY_TOKEN).remove(KEY_DATA).apply()
                        }
                        423 -> state = "locked" // night lock
                        else -> state = "offline"
                    }
                    conn.disconnect()
                } catch (e: Exception) {
                    state = "offline"
                }
                prefs(app).edit().putString(KEY_STATE, state).apply()
                Handler(Looper.getMainLooper()).post { render(app) }
            }.start()
        }

        // ---- drawing ----

        private val ROWS = intArrayOf(R.id.w_row1, R.id.w_row2, R.id.w_row3, R.id.w_row4)
        private val BARS = intArrayOf(R.id.w_bar1, R.id.w_bar2, R.id.w_bar3, R.id.w_bar4)
        private val TITLES = intArrayOf(R.id.w_title1, R.id.w_title2, R.id.w_title3, R.id.w_title4)
        private val SUBS = intArrayOf(R.id.w_sub1, R.id.w_sub2, R.id.w_sub3, R.id.w_sub4)

        // Same colours as the app: low white, medium yellow, high orange, urgent red.
        private fun barColor(p: String) = when (p) {
            "low" -> Color.parseColor("#888780")
            "high" -> Color.parseColor("#E5741C")
            "urgent" -> Color.parseColor("#D64545")
            else -> Color.parseColor("#D9A400")
        }

        private fun rowColor(p: String) = when (p) {
            "low" -> Color.parseColor("#FFFFFF")
            "high" -> Color.parseColor("#FFE9D6")
            "urgent" -> Color.parseColor("#FFE0E0")
            else -> Color.parseColor("#FFF6D1")
        }

        private fun openApp(context: Context, ticketId: String?, requestCode: Int): PendingIntent {
            val intent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                if (ticketId != null) {
                    // Same extras as a tapped alarm: the app opens this ticket.
                    putExtra(TaskAlarmNotifier.EXTRA_TICKET, ticketId)
                    putExtra(TaskAlarmNotifier.EXTRA_TAG, "widget")
                    putExtra(TaskAlarmNotifier.EXTRA_ACCEPT, false)
                }
            }
            // Android 15+ blocks opening an app from a widget tap unless the app that
            // made the tap action allows it. This "allowed" is why taps now work.
            val options = if (Build.VERSION.SDK_INT >= 35) {
                @Suppress("DEPRECATION")
                ActivityOptions.makeBasic()
                    .setPendingIntentCreatorBackgroundActivityStartMode(ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED)
                    .toBundle()
            } else {
                null
            }
            return PendingIntent.getActivity(
                context, requestCode, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE, options
            )
        }

        // "Due 18 Dec, 6:00 PM", or "Overdue since 14 Dec" when the time has passed.
        private fun dueText(iso: String, overdue: Boolean): String? {
            return try {
                val parser = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", Locale.US)
                parser.timeZone = TimeZone.getTimeZone("UTC")
                val d: Date = parser.parse(iso.take(19)) ?: return null
                if (overdue) "OVERDUE since " + SimpleDateFormat("d MMM", Locale.ENGLISH).format(d)
                else "Due " + SimpleDateFormat("d MMM, h:mm a", Locale.ENGLISH).format(d)
            } catch (e: Exception) {
                null
            }
        }

        fun render(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, TicketsWidget::class.java))
            if (ids.isEmpty()) return
            val p = prefs(context)
            val state = p.getString(KEY_STATE, if (p.getString(KEY_TOKEN, null) == null) "loggedOut" else "loading")
            val views = RemoteViews(context.packageName, R.layout.tickets_widget)

            views.setOnClickPendingIntent(R.id.w_root, openApp(context, null, 9003)) // empty space: open the app
            views.setOnClickPendingIntent(R.id.w_header, openApp(context, null, 9000))
            // The three numbers are tabs: they choose which tickets the list shows.
            val tabs = listOf(Triple(R.id.w_open, "all", 9010), Triple(R.id.w_overdue, "overdue", 9011), Triple(R.id.w_accept, "toAccept", 9012))
            val filter = p.getString(KEY_FILTER, "all") ?: "all"
            for ((id, f, code) in tabs) {
                val tap = Intent(context, TicketsWidget::class.java).setAction(ACTION_FILTER).putExtra("filter", f)
                views.setOnClickPendingIntent(
                    id,
                    PendingIntent.getBroadcast(context, code, tap, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                )
                // Selected tab: light blue box behind it.
                views.setInt(id, "setBackgroundColor", if (f == filter) Color.parseColor("#E3EBFD") else Color.TRANSPARENT)
            }
            val refresh = Intent(context, TicketsWidget::class.java).setAction(ACTION_REFRESH)
            views.setOnClickPendingIntent(
                R.id.w_refresh,
                PendingIntent.getBroadcast(context, 9001, refresh, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            )

            val data = p.getString(KEY_DATA, null)?.let { runCatching { JSONObject(it) }.getOrNull() }
            if (state == "loggedOut" || data == null) {
                views.setViewVisibility(R.id.w_counts, View.GONE)
                ROWS.forEach { views.setViewVisibility(it, View.GONE) }
                views.setViewVisibility(R.id.w_message, View.VISIBLE)
                views.setTextViewText(
                    R.id.w_message,
                    when (state) {
                        "loggedOut" -> "Open the app and log in to see your tickets"
                        "locked" -> "App is locked for the night"
                        "offline" -> "No internet. Tap ⟳ to try again"
                        else -> "Loading…"
                    }
                )
                views.setOnClickPendingIntent(R.id.w_message, openApp(context, null, 9002))
                views.setTextViewText(R.id.w_updated, "")
                manager.updateAppWidget(ids, views)
                return
            }

            // Admin: "All tickets", employee: "My tickets" (the server decides).
            views.setTextViewText(R.id.w_heading, data.optString("title", "My tickets"))
            val admin = data.optString("title") == "All tickets"
            val counts = data.optJSONObject("counts") ?: JSONObject()
            views.setViewVisibility(R.id.w_counts, View.VISIBLE)
            views.setTextViewText(R.id.w_open, "${counts.optInt("active")}\nOpen")
            views.setTextViewText(R.id.w_overdue, "${counts.optInt("overdue")}\nOverdue")
            views.setTextViewText(R.id.w_accept, "${counts.optInt("toAccept")}\nTo accept")

            val all = data.optJSONArray("tickets")
            val tickets = mutableListOf<JSONObject>()
            for (i in 0 until (all?.length() ?: 0)) {
                val t = all!!.getJSONObject(i)
                val keep = when (filter) {
                    "overdue" -> t.optBoolean("overdue")
                    "toAccept" -> t.optBoolean("toAccept")
                    else -> true
                }
                if (keep) tickets.add(t)
            }
            val n = tickets.size
            for (i in ROWS.indices) {
                if (i >= n) {
                    views.setViewVisibility(ROWS[i], View.GONE)
                    continue
                }
                val t = tickets[i]
                val priority = t.optString("priority", "medium")
                views.setViewVisibility(ROWS[i], View.VISIBLE)
                views.setInt(ROWS[i], "setBackgroundColor", rowColor(priority))
                views.setInt(BARS[i], "setBackgroundColor", barColor(priority))
                views.setTextViewText(TITLES[i], "${t.optString("code")}  ${t.optString("title")}")
                val parts = mutableListOf(priority.replaceFirstChar { it.uppercase() })
                if (t.optBoolean("toAccept")) parts.add(if (admin) "Not accepted yet" else "Tap to accept")
                if (!t.isNull("dueAt")) dueText(t.optString("dueAt"), t.optBoolean("overdue"))?.let { parts.add(it) }
                views.setTextViewText(SUBS[i], parts.joinToString(" · "))
                views.setTextColor(SUBS[i], if (t.optBoolean("overdue")) Color.parseColor("#D64545") else Color.parseColor("#5F5E5A"))
                views.setOnClickPendingIntent(ROWS[i], openApp(context, t.optString("id"), 9100 + i))
            }
            views.setViewVisibility(R.id.w_message, if (n == 0) View.VISIBLE else View.GONE)
            if (n == 0) {
                views.setTextViewText(
                    R.id.w_message,
                    when (filter) {
                        "overdue" -> "Nothing overdue 👍"
                        "toAccept" -> if (admin) "Every task has been accepted" else "Nothing waiting for you to accept"
                        else -> if (admin) "No open tickets 🎉" else "No open tickets assigned to you 🎉"
                    }
                )
            }

            val time = p.getLong(KEY_TIME, 0)
            val label = if (time == 0L) "" else SimpleDateFormat("h:mm a", Locale.ENGLISH).format(Date(time))
            views.setTextViewText(
                R.id.w_updated,
                when (state) {
                    "offline" -> "Offline · $label"
                    "locked" -> "Locked · $label"
                    "loading" -> "Updating…"
                    else -> if (label.isEmpty()) "" else "Updated $label"
                }
            )
            manager.updateAppWidget(ids, views)
        }
    }
}
