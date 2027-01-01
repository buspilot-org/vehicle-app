package org.buspilot.cardata

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.location.LocationRequest
import android.os.Build
import android.os.Bundle
import android.os.IBinder
import android.os.Looper

/** Keeps the check going with the phone's screen off, and listens to the phone's own positions. */
class RecordService : Service() {
    private val locations by lazy { getSystemService(LocationManager::class.java) }
    private val combined = Listener("phone") { run, fix -> run.comparison.phoneFix(fix) }
    private val gps = Listener("phone_gps") { run, fix -> run.comparison.gpsFix(fix) }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (Check.now != null) return START_NOT_STICKY
        try {
            startForeground(1, notification())
        } catch (e: RuntimeException) {
            // No location permission (any more).
            stopSelf()
            return START_NOT_STICKY
        }
        Check.start(this)
        // The same as Crew: OwnPosition.kt.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && locations.allProviders.contains(LocationManager.FUSED_PROVIDER)) {
            listen(combined, Check.now?.comparison?.phone) {
                val request = LocationRequest.Builder(1000).setQuality(LocationRequest.QUALITY_HIGH_ACCURACY).build()
                locations.requestLocationUpdates(LocationManager.FUSED_PROVIDER, request, mainExecutor, combined)
            }
            listen(gps, Check.now?.comparison?.phoneGps) { fromGps(gps) }
        } else {
            listen(combined, Check.now?.comparison?.phone) { fromGps(combined) }
            Check.now?.comparison?.phoneGps?.missing("the same as the line above on this phone")
        }
        return START_NOT_STICKY
    }

    private fun fromGps(to: LocationListener) = locations.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000, 0f, to, Looper.getMainLooper())

    private fun listen(to: Listener, series: Series?, ask: () -> Unit) {
        try {
            ask()
        } catch (e: RuntimeException) {
            series?.missing("not given (${e.javaClass.simpleName})")
            Check.now?.value(to.name, "failed")
        }
    }

    override fun onDestroy() {
        locations.removeUpdates(combined)
        locations.removeUpdates(gps)
        Check.end()
    }

    private fun notification(): Notification {
        getSystemService(NotificationManager::class.java)
            .createNotificationChannel(NotificationChannel("check", "Running check", NotificationManager.IMPORTANCE_LOW))
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        return Notification.Builder(this, "check").setSmallIcon(R.drawable.icon).setContentTitle("Car data check is running")
            .setContentText("Records the car's and the phone's positions").setContentIntent(open).setOngoing(true).build()
    }

    private class Listener(val name: String, private val on: (Run, Fix) -> Unit) : LocationListener {
        override fun onLocationChanged(location: Location) {
            val run = Check.now ?: return
            on(run, location.fix(location.elapsedRealtimeNanos / 1_000_000))
            run.value(name, location)
        }

        // Android before 11 calls these and has no default for them.
        override fun onProviderEnabled(provider: String) = Unit

        override fun onProviderDisabled(provider: String) = Unit

        @Deprecated("Never called from Android 10 on")
        override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit
    }

    companion object {
        fun start(context: Context) {
            context.startForegroundService(Intent(context, RecordService::class.java))
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, RecordService::class.java))
        }
    }
}

fun Location.fix(ms: Long) = Fix(ms, latitude, longitude, if (hasSpeed()) speed.toDouble() else null, if (hasBearing()) bearing.toDouble() else null)

fun Run.value(what: String, l: Location, ageMs: Long = android.os.SystemClock.elapsedRealtime() - l.elapsedRealtimeNanos / 1_000_000) = value(
    what, "comes", l.latitude, l.longitude, if (l.hasAccuracy()) l.accuracy else null, if (l.hasSpeed()) l.speed else null, if (l.hasBearing()) l.bearing else null, ageMs, l.provider.orEmpty(),
)
