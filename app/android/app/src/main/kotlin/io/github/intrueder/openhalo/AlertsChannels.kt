package io.github.intrueder.openhalo

import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

/** The Android side of app/lib/alerts/android_alerts.dart. */
object AlertsChannels {
    private const val PREFIX = "io.github.intrueder.openhalo"

    fun register(context: Context, messenger: BinaryMessenger) {
        MethodChannel(messenger, "$PREFIX/alerts").setMethodCallHandler { call, result ->
            when (call.method) {
                "notificationAccessGranted" -> result.success(notificationAccessGranted(context))
                "openNotificationAccessSettings" -> {
                    openNotificationAccessSettings(context)
                    result.success(null)
                }
                // Reading every label takes a while on a phone with many apps.
                "launchableApps" -> thread {
                    try {
                        val apps = launchableApps(context)
                        Handler(Looper.getMainLooper()).post { result.success(apps) }
                    } catch (e: Exception) {
                        Handler(Looper.getMainLooper()).post {
                            result.error("launchable_apps", e.message, null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, "$PREFIX/phone_state").setStreamHandler(PhoneStateStream(context))
        EventChannel(messenger, "$PREFIX/notifications").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                HaloNotificationListener.sink = events
            }

            override fun onCancel(arguments: Any?) {
                HaloNotificationListener.sink = null
            }
        })
    }

    private fun listener(context: Context) = ComponentName(context, HaloNotificationListener::class.java)

    private fun notificationAccessGranted(context: Context): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            return context.getSystemService(NotificationManager::class.java)
                .isNotificationListenerAccessGranted(listener(context))
        }
        val enabled = Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners") ?: ""
        return enabled.split(':').any { ComponentName.unflattenFromString(it) == listener(context) }
    }

    private fun openNotificationAccessSettings(context: Context) {
        val list = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            context.startActivity(list)
            return
        }
        // Straight to this app's switch, where the phone has that page.
        val detail = Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
            .putExtra(Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME, listener(context).flattenToString())
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            context.startActivity(detail)
        } catch (e: ActivityNotFoundException) {
            context.startActivity(list)
        }
    }

    /** Apps with a launcher icon; the manifest's queries element makes them visible. */
    private fun launchableApps(context: Context): List<Map<String, String>> {
        val packages = context.packageManager
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return packages.queryIntentActivities(launcher, 0)
            .map { it.activityInfo.applicationInfo }
            .filter { it.packageName != context.packageName }
            .distinctBy { it.packageName }
            .map { mapOf("package" to it.packageName, "label" to packages.getApplicationLabel(it).toString()) }
    }
}
