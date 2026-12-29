package com.ness.cotton

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "cotton/notifications"
    private val REQ_POST_NOTIFICATIONS = 1001
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var channel: MethodChannel? = null
    private var initialRoute: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).also { ch ->
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestPermission" -> requestNotificationPermission(result)
                    "getInitialRoute" -> {
                        val route = initialRoute ?: extractRoute(intent)
                        initialRoute = null
                        result.success(route)
                    }
                    "schedule" -> {
                        val id = call.argument<Int>("id") ?: 0
                        val title = call.argument<String>("title") ?: "cotton"
                        val body = call.argument<String>("body") ?: ""
                        val triggerAtMillis = (call.argument<Number>("triggerAtMillis") ?: 0L).toLong()
                        val encryptBoxId = call.argument<Int>("encryptBoxId") ?: -1
                        val expiresAtMillis = (call.argument<Number>("expiresAtMillis") ?: 0L).toLong()
                        try {
                            scheduleNotification(id, title, body, triggerAtMillis, encryptBoxId, expiresAtMillis)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("schedule_failed", e.message, null)
                        }
                    }
                    "cancel" -> {
                        val id = call.argument<Int>("id") ?: 0
                        cancelNotification(id)
                        result.success(true)
                    }
                    "canScheduleExact" -> result.success(NotificationScheduler.canScheduleExact(this))
                    "openExactAlarmSettings" -> {
                        openExactAlarmSettings()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cotton/app").setMethodCallHandler { call, result ->
            when (call.method) {
                "version" -> result.success(appVersion())
                "openUrl" -> result.success(openUrl(call.arguments as String))
                else -> result.notImplemented()
            }
        }

        // Capture launch intent route.
        initialRoute = extractRoute(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val route = extractRoute(intent)
        if (route != null) {
            channel?.invokeMethod("onRoute", route)
        }
    }

    private fun extractRoute(intent: Intent?): String? {
        if (intent == null) return null
        val route = intent.getStringExtra("route")
        return if (intent.getBooleanExtra("fromNotification", false)) route ?: "/cotton" else route
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(true)
            return
        }
        val granted = ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        if (granted) {
            result.success(true)
            return
        }
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_POST_NOTIFICATIONS)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_POST_NOTIFICATIONS) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
        }
    }

    private fun openExactAlarmSettings() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        try {
            startActivity(
                Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName"))
            )
        } catch (_: ActivityNotFoundException) {
            // This device has no such screen: reminders stay inexact.
        }
    }

    private fun appVersion(): Map<String, Any?> {
        val info = packageManager.getPackageInfo(packageName, 0)
        @Suppress("DEPRECATION")
        val build = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode else info.versionCode.toLong()
        return mapOf("name" to info.versionName, "build" to build)
    }

    /** Opens a web address outside the app. Returns whether something could. */
    private fun openUrl(url: String): Boolean = try {
        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addCategory(Intent.CATEGORY_BROWSABLE))
        true
    } catch (_: ActivityNotFoundException) {
        false
    }

    private fun scheduleNotification(id: Int, title: String, body: String, triggerAtMillis: Long, encryptBoxId: Int, expiresAtMillis: Long) {
        NotificationScheduler.schedule(this, id, title, body, triggerAtMillis, encryptBoxId, expiresAtMillis)
    }

    private fun cancelNotification(id: Int) {
        NotificationScheduler.cancel(this, id)
    }
}
