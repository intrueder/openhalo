package io.github.intrueder.openhalo

import android.annotation.TargetApi
import android.content.Context
import android.os.Build
import android.telephony.PhoneStateListener
import android.telephony.TelephonyCallback
import android.telephony.TelephonyManager
import io.flutter.plugin.common.EventChannel

/**
 * Sends "ringing", "offHook" or "idle" to Dart whenever the phone's call state changes, starting
 * with the current one. It never asks for the caller's number.
 */
class PhoneStateStream(private val context: Context) : EventChannel.StreamHandler {
    private var stop: (() -> Unit)? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        val telephony = context.getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
        try {
            stop = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                Api31.listen(context, telephony, events)
            } else {
                listenLegacy(telephony, events)
            }
        } catch (e: SecurityException) {
            events.error("permission", "READ_PHONE_STATE is not granted", null)
            events.endOfStream()
        }
    }

    override fun onCancel(arguments: Any?) {
        stop?.invoke()
        stop = null
    }

    @Suppress("DEPRECATION")
    private fun listenLegacy(telephony: TelephonyManager, events: EventChannel.EventSink): () -> Unit {
        val listener = object : PhoneStateListener() {
            @Deprecated("Replaced by TelephonyCallback on Android 12")
            override fun onCallStateChanged(state: Int, phoneNumber: String?) = events.success(name(state))
        }
        telephony.listen(listener, PhoneStateListener.LISTEN_CALL_STATE)
        return { telephony.listen(listener, PhoneStateListener.LISTEN_NONE) }
    }

    /** Apart, so that older Android versions never load a class they do not have. */
    @TargetApi(Build.VERSION_CODES.S)
    private object Api31 {
        fun listen(context: Context, telephony: TelephonyManager, events: EventChannel.EventSink): () -> Unit {
            val callback = object : TelephonyCallback(), TelephonyCallback.CallStateListener {
                override fun onCallStateChanged(state: Int) = events.success(name(state))
            }
            telephony.registerTelephonyCallback(context.mainExecutor, callback)
            return { telephony.unregisterTelephonyCallback(callback) }
        }
    }

    private companion object {
        fun name(state: Int) = when (state) {
            TelephonyManager.CALL_STATE_RINGING -> "ringing"
            TelephonyManager.CALL_STATE_OFFHOOK -> "offHook"
            else -> "idle"
        }
    }
}
