package io.github.intrueder.openhalo

import android.app.Notification
import android.app.NotificationManager
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import io.flutter.plugin.common.EventChannel
import java.util.concurrent.ConcurrentHashMap

/**
 * Passes notifications of other apps to Dart: package, app name and three flags, never the
 * title or the text. Android binds this service whenever the user granted notification access, also with
 * the app closed; nothing is read unless the Dart side listens.
 */
class HaloNotificationListener : NotificationListenerService() {
    private val main = Handler(Looper.getMainLooper())
    private val labels = ConcurrentHashMap<String, String>()

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (sink == null || sbn.packageName == packageName) return
        val notification = sbn.notification
        val ranking = NotificationListenerService.Ranking()
        // Before Android 8 a notification has no channel, hence no importance to read.
        val ranked = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            currentRanking?.getRanking(sbn.key, ranking) ?: false
        val event = mapOf(
            "package" to sbn.packageName,
            "label" to label(sbn.packageName),
            "ongoing" to sbn.isOngoing,
            "groupSummary" to (notification.flags and Notification.FLAG_GROUP_SUMMARY != 0),
            "silent" to (ranked && ranking.importance < NotificationManager.IMPORTANCE_DEFAULT),
        )
        main.post { sink?.success(event) }
    }

    private fun label(packageName: String): String = labels.computeIfAbsent(packageName) { pkg ->
        try {
            packageManager.getApplicationLabel(packageManager.getApplicationInfo(pkg, 0)).toString()
        } catch (e: PackageManager.NameNotFoundException) {
            pkg
        }
    }

    companion object {
        /** Set while the Dart side listens. */
        @Volatile
        var sink: EventChannel.EventSink? = null
    }
}
