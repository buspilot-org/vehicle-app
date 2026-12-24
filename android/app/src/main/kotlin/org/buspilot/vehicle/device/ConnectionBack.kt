package org.buspilot.vehicle.device

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel

/**
 * Event channel for lib/src/device/connection_back.dart: one event each time
 * a network that Android checked reaches the internet comes up
 * (vehicle-app#207). Only listens while the Dart side does.
 * ACCESS_NETWORK_STATE comes with the Traccar SDK.
 */
class ConnectionBack private constructor(private val context: Context) : EventChannel.StreamHandler {
    private val main = Handler(Looper.getMainLooper())
    private var callback: ConnectivityManager.NetworkCallback? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        stop()
        val cm = context.getSystemService(ConnectivityManager::class.java) ?: return
        val watch = Watch(workingNetwork(cm)) {
            main.post { if (callback === it) events.success(null) }
        }
        try {
            cm.registerDefaultNetworkCallback(watch)
            callback = watch
        } catch (e: RuntimeException) {
            // Not available: the app calls again at its own pace.
        }
    }

    override fun onCancel(arguments: Any?) = stop()

    private fun stop() {
        val old = callback ?: return
        callback = null
        try {
            context.getSystemService(ConnectivityManager::class.java)?.unregisterNetworkCallback(old)
        } catch (e: RuntimeException) {
            // Already gone.
        }
    }

    /** Called on one background thread; [working] is the network last known to work. */
    private class Watch(
        private var working: Network?,
        private val onBack: (Watch) -> Unit,
    ) : ConnectivityManager.NetworkCallback() {
        override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) {
            // Also called for every change of signal strength.
            if (!caps.works()) {
                if (network == working) working = null
            } else if (network != working) {
                working = network
                onBack(this)
            }
        }

        override fun onLost(network: Network) {
            if (network == working) working = null
        }
    }

    companion object {
        private const val NAME = "org.buspilot.vehicle/connectionBack"

        /** The one for the activity's engine now; an engine that went without cancelling leaves no callback behind. */
        private var current: ConnectionBack? = null

        fun register(engine: FlutterEngine, context: Context) {
            current?.stop()
            val handler = ConnectionBack(context.applicationContext)
            current = handler
            EventChannel(engine.dartExecutor.binaryMessenger, NAME).setStreamHandler(handler)
        }

        private fun NetworkCapabilities.works() =
            hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
                hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)

        private fun workingNetwork(cm: ConnectivityManager): Network? = try {
            cm.activeNetwork?.takeIf { cm.getNetworkCapabilities(it)?.works() == true }
        } catch (e: RuntimeException) {
            null
        }
    }
}
