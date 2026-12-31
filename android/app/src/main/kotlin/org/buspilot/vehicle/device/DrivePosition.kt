package org.buspilot.vehicle.device

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.util.Log
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import org.buspilot.vehicle.MainActivity
import org.buspilot.vehicle.R

/**
 * Event channel for lib/src/test_drive/drive_fix.dart: this phone's place
 * about once a second while a drive is recorded or driven again
 * (vehicle-app#259). Unlike [OwnPosition] on its own also with the screen
 * off: [DriveService] runs meanwhile. The places stay in the app.
 */
class DrivePosition private constructor(private val context: Context) : EventChannel.StreamHandler {
    private val position = OwnPosition(context)

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        val texts = arguments as? Map<*, *>
        position.onListen(null, events)
        if (!position.listening) return
        try {
            // Not startForegroundService: Crew is on the screen now, and that
            // one crashes the app when it is stopped again right away.
            context.startService(
                Intent(context, DriveService::class.java)
                    .putExtra(DriveService.TITLE, texts?.get("title") as? String)
                    .putExtra(DriveService.TEXT, texts?.get("text") as? String),
            )
        } catch (e: IllegalStateException) {
            // Behind another app by now: positions come while Crew is in front.
            Log.w("DrivePosition", "no service", e)
        }
    }

    override fun onCancel(arguments: Any?) = stop()

    fun stop() {
        position.stop()
        context.stopService(Intent(context, DriveService::class.java))
    }

    companion object {
        private const val NAME = "org.buspilot.vehicle/drivePosition"

        fun register(engine: FlutterEngine, context: Context): DrivePosition {
            val handler = DrivePosition(context.applicationContext)
            EventChannel(engine.dartExecutor.binaryMessenger, NAME).setStreamHandler(handler)
            return handler
        }
    }
}

/**
 * Keeps Android giving positions with the screen off, and says so in a
 * notification. Its own service, not the shift's: nothing of it is left when
 * a shift starts.
 */
class DriveService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val title = intent?.getStringExtra(TITLE) ?: getString(applicationInfo.labelRes)
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(NotificationChannel(CHANNEL, title, NotificationManager.IMPORTANCE_LOW))
        }
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(this, CHANNEL) else Notification.Builder(this)
        val notification = builder
            .setSmallIcon(R.drawable.ic_tracker_notification)
            .setContentTitle(title)
            .setContentText(intent?.getStringExtra(TEXT))
            .setContentIntent(open)
            .setOngoing(true)
            .build()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION)
            } else {
                startForeground(ID, notification)
            }
        } catch (e: RuntimeException) {
            // Not allowed now: positions come while Crew is in front.
            Log.w("DriveService", "not in the foreground", e)
            stopSelf()
        }
        // The recording lives in the app: without it there is nothing to keep.
        return START_NOT_STICKY
    }

    companion object {
        const val TITLE = "title"
        const val TEXT = "text"
        private const val CHANNEL = "test_drive"
        private const val ID = 0x7AC1
    }
}
