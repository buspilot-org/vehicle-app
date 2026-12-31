package org.buspilot.vehicle.device

import android.content.Context
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.location.LocationRequest
import android.os.Build
import android.os.Bundle
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel

/**
 * Event channel for lib/src/device/own_position.dart: this device's place
 * about once a second, for the map on a tablet (vehicle-app#249). Only
 * listens while the Dart side does. The Traccar SDK, which sends the
 * positions, does not hand them to the app. Uses the location permission
 * the app has; without it there are no events.
 */
class OwnPosition internal constructor(private val context: Context) : EventChannel.StreamHandler {
    private var listener: LocationListener? = null

    /** Android gives positions now. */
    val listening get() = listener != null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        stop()
        val lm = context.getSystemService(LocationManager::class.java) ?: return events.endOfStream()
        val own = Listener(events)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && lm.allProviders.contains(LocationManager.FUSED_PROVIDER)) {
                val request = LocationRequest.Builder(INTERVAL_MS).setQuality(LocationRequest.QUALITY_HIGH_ACCURACY).build()
                lm.requestLocationUpdates(LocationManager.FUSED_PROVIDER, request, context.mainExecutor, own)
            } else {
                lm.requestLocationUpdates(LocationManager.GPS_PROVIDER, INTERVAL_MS, 0f, own, Looper.getMainLooper())
            }
            listener = own
        } catch (e: RuntimeException) {
            // No permission or no such provider: the map keeps the engine's
            // place; the Dart side asks again later.
            events.endOfStream()
        }
    }

    override fun onCancel(arguments: Any?) = stop()

    /** Also when the engine goes without the Dart side cancelling. */
    fun stop() {
        val old = listener ?: return
        listener = null
        try {
            context.getSystemService(LocationManager::class.java)?.removeUpdates(old)
        } catch (e: RuntimeException) {
            // Already gone.
        }
    }

    private inner class Listener(private val events: EventChannel.EventSink) : LocationListener {
        override fun onLocationChanged(location: Location) {
            if (listener !== this) return
            events.success(
                mapOf(
                    "lat" to location.latitude,
                    "lon" to location.longitude,
                    "accuracy" to if (location.hasAccuracy()) location.accuracy.toDouble() else null,
                    "bearing" to if (location.hasBearing()) location.bearing.toDouble() else null,
                    "speedKmh" to if (location.hasSpeed()) location.speed * 3.6 else null,
                ),
            )
        }

        // Android before 11 calls these and has no default for them.
        override fun onProviderEnabled(provider: String) = Unit

        override fun onProviderDisabled(provider: String) = Unit

        @Deprecated("Never called from Android 10 on")
        override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit
    }

    companion object {
        private const val NAME = "org.buspilot.vehicle/ownPosition"

        /** The same for the car's screen (vehicle-app#255), which may listen at the same time. */
        const val CAR = "org.buspilot.vehicle/carPosition"
        private const val INTERVAL_MS = 1000L

        fun register(engine: FlutterEngine, context: Context, name: String = NAME): OwnPosition {
            val handler = OwnPosition(context.applicationContext)
            EventChannel(engine.dartExecutor.binaryMessenger, name).setStreamHandler(handler)
            return handler
        }
    }
}
