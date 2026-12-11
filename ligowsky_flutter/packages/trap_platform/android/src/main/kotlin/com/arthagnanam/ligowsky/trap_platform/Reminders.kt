package com.arthagnanam.ligowsky.trap_platform

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.SystemClock

/**
 * The unfinished-round reminder (ADR-011): local only, no server, no push. Scheduled with `setAndAllowWhileIdle`,
 * with no alarm permission: Android gives it a window of 75 % of the delay, so it fires 20 to 35 minutes after the
 * shooter leaves, and it is delivered even while the phone dozes in a pocket, which is when the reminder matters
 * (owner's decision, 20 Nov 2026, after trying `setWindow` with a 10-minute window, which Doze may hold much longer).
 * Lost if the phone restarts (no boot permission).
 */
internal object Reminders {
    private const val CHANNEL = "round_reminders"
    private const val ACTION = "com.arthagnanam.ligowsky.trap_platform.REMINDER"
    private const val PREFS = "ligowsky_platform"
    private const val SCHEDULED = "reminders"

    private fun manager(context: Context) = context.getSystemService(NotificationManager::class.java)
    private fun alarms(context: Context) = context.getSystemService(AlarmManager::class.java)

    /** True when this app may post: the permission on Android 13 and later, and notifications on for the app. */
    fun allowed(context: Context): Boolean {
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return false
        return manager(context).areNotificationsEnabled()
    }

    private fun intent(context: Context, id: String, title: String?, body: String?) =
        Intent(context, ReminderReceiver::class.java).apply {
            action = ACTION
            // one alarm per round: the data address makes each reminder's PendingIntent its own
            data = Uri.parse("ligowsky-reminder:" + Uri.encode(id))
            if (title != null) putExtra("title", title)
            if (body != null) putExtra("body", body)
            putExtra("id", id)
        }

    fun schedule(context: Context, id: String, title: String, body: String, afterMs: Long) {
        val pending = PendingIntent.getBroadcast(
            context, 0, intent(context, id, title, body),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        alarms(context).setAndAllowWhileIdle(
            AlarmManager.ELAPSED_REALTIME_WAKEUP, SystemClock.elapsedRealtime() + afterMs, pending
        )
        remember(context) { it + id }
    }

    fun cancel(context: Context, id: String) {
        PendingIntent.getBroadcast(
            context, 0, intent(context, id, null, null),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_NO_CREATE
        )?.let {
            alarms(context).cancel(it)
            it.cancel()
        }
        manager(context).cancel(id, 1)
        remember(context) { it - id }
    }

    fun cancelAll(context: Context) {
        val ids = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getStringSet(SCHEDULED, emptySet()).orEmpty()
        for (id in ids.toList()) cancel(context, id)
    }

    private fun remember(context: Context, change: (Set<String>) -> Set<String>) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val now = prefs.getStringSet(SCHEDULED, emptySet()).orEmpty()
        prefs.edit().putStringSet(SCHEDULED, change(now)).apply()
    }

    /** Posts the reminder: quiet (low importance, no sound), tap opens the app. */
    fun post(context: Context, id: String, title: String, body: String) {
        remember(context) { it - id }
        if (!allowed(context)) return
        val nm = manager(context)
        if (nm.getNotificationChannel(CHANNEL) == null) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "Round reminders", NotificationManager.IMPORTANCE_LOW).apply {
                    description = "A quiet reminder when a round is left unfinished."
                }
            )
        }
        val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)?.apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val open = launch?.let {
            PendingIntent.getActivity(context, 0, it, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        }
        val n = Notification.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ligowsky_stat_reminder)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setCategory(Notification.CATEGORY_REMINDER)
            .setAutoCancel(true)
            .apply { if (open != null) setContentIntent(open) }
            .build()
        nm.notify(id, 1, n)
    }
}

/** The alarm's receiver; not exported, so only this app's own alarm reaches it. */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getStringExtra("id") ?: return
        Reminders.post(context, id, intent.getStringExtra("title") ?: "Round not finished", intent.getStringExtra("body") ?: "")
    }
}
