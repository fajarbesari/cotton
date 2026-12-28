package com.example.cotton

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONObject

object NotificationScheduler {
    const val PREFS_NAME = "cotton_scheduled_alarms"

    fun schedule(context: Context, id: Int, title: String, body: String, triggerAtMillis: Long, encryptBoxId: Int, expiresAtMillis: Long = 0L, persist: Boolean = true) {
        val intent = Intent(context, ScheduledNotificationReceiver::class.java).apply {
            putExtra("id", id)
            putExtra("title", title)
            putExtra("body", body)
            putExtra("encryptBoxId", encryptBoxId)
            putExtra("expiresAtMillis", expiresAtMillis)
        }
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pendingIntent)
            } else {
                alarmManager.setExact(AlarmManager.RTC_WAKEUP, triggerAtMillis, pendingIntent)
            }
        } catch (se: SecurityException) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pendingIntent)
            } else {
                alarmManager.set(AlarmManager.RTC_WAKEUP, triggerAtMillis, pendingIntent)
            }
        }

        if (persist) save(context, id, title, body, triggerAtMillis, encryptBoxId, expiresAtMillis)
    }

    fun cancel(context: Context, id: Int) {
        val intent = Intent(context, ScheduledNotificationReceiver::class.java)
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarmManager.cancel(pendingIntent)
        // The note is gone, so a reminder that is already showing is outdated.
        (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(id)
        remove(context, id)
    }

    fun canScheduleExact(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        return (context.getSystemService(Context.ALARM_SERVICE) as AlarmManager).canScheduleExactAlarms()
    }

    fun rescheduleAll(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        val entries = prefs.all.toMap()
        for ((key, value) in entries) {
            try {
                val json = JSONObject(value as String)
                val id = json.optInt("id", key.toIntOrNull() ?: continue)
                val title = json.optString("title", "cotton")
                val body = json.optString("body", "")
                val triggerAtMillis = json.optLong("triggerAtMillis", 0L)
                val encryptBoxId = json.optInt("encryptBoxId", -1)
                val expiresAtMillis = json.optLong("expiresAtMillis", 0L)
                if (triggerAtMillis <= now && expiresAtMillis <= now) {
                    // Past-due: remove stale record (note expiry handled in app).
                    // While the note can still be opened, the alarm fires at once.
                    prefs.edit().remove(key).apply()
                    continue
                }
                schedule(context, id, title, body, triggerAtMillis, encryptBoxId, expiresAtMillis, persist = false)
            } catch (_: Exception) {
                prefs.edit().remove(key).apply()
            }
        }
    }

    private fun save(context: Context, id: Int, title: String, body: String, triggerAtMillis: Long, encryptBoxId: Int, expiresAtMillis: Long) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val json = JSONObject()
            .put("id", id)
            .put("title", title)
            .put("body", body)
            .put("triggerAtMillis", triggerAtMillis)
            .put("encryptBoxId", encryptBoxId)
            .put("expiresAtMillis", expiresAtMillis)
        prefs.edit().putString(id.toString(), json.toString()).apply()
    }

    fun remove(context: Context, id: Int) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().remove(id.toString()).apply()
    }
}
