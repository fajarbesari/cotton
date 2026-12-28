package com.example.cotton

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat

class ScheduledNotificationReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra("id", 0)
        val title = intent.getStringExtra("title") ?: "cotton"
        val body = intent.getStringExtra("body") ?: ""
        val encryptBoxId = intent.getIntExtra("encryptBoxId", -1)
        val expiresAtMillis = intent.getLongExtra("expiresAtMillis", 0L)

        // Delivered, so a reboot must not bring it back.
        NotificationScheduler.remove(context, id)

        // Without exact alarms Android may deliver this after the reminder has
        // stopped being true.
        val remainingMillis = expiresAtMillis - System.currentTimeMillis()
        if (expiresAtMillis > 0L && remainingMillis <= 0L) return

        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channelId = "cotton_schedule"

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(channelId, "cotton schedule reminders", NotificationManager.IMPORTANCE_HIGH)
            channel.description = "Reminders for scheduled cotton decryption windows"
            manager.createNotificationChannel(channel)
        }

        val launchIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("route", "/cotton")
            putExtra("encryptBoxId", encryptBoxId)
            putExtra("fromNotification", true)
        }

        val contentIntent = PendingIntent.getActivity(
            context,
            id,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = NotificationCompat.Builder(context, channelId)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setContentIntent(contentIntent)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
        if (expiresAtMillis > 0L) builder.setTimeoutAfter(remainingMillis)

        manager.notify(id, builder.build())
    }
}
