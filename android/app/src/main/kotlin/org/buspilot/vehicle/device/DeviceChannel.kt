package org.buspilot.vehicle.device

import android.app.Activity
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.database.DatabaseErrorHandler
import android.database.DatabaseUtils
import android.database.sqlite.SQLiteDatabase
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Platform channel for lib/src/device/device_channel.dart. Registered on the
 * app's engine only ([org.buspilot.vehicle.CrewEngine]); the battery reading
 * lives in packages/buspilot_battery so the background service can use it too.
 *
 * The phone's screen may be gone while the car shows Crew: what needs it does
 * nothing then.
 */
object DeviceChannel {
    const val NAME = "org.buspilot.vehicle/device"

    private var keepScreenOn = false
    private var dim = false

    /** A new phone screen gets what the app asked of the last one. */
    fun screenOpened(activity: Activity) = applyTo(activity)

    private fun applyTo(activity: Activity) {
        val window = activity.window
        // The on-the-road screen stays readable on the dashboard.
        val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        if (keepScreenOn) window.addFlags(flag) else window.clearFlags(flag)
        // Only this window; the phone's own brightness setting stays.
        val attributes = window.attributes
        attributes.screenBrightness = if (dim) 0.05f else WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
        window.attributes = attributes
    }

    /** [screen] is the phone's screen, null while there is none. */
    fun register(engine: FlutterEngine, app: Context, screen: () -> Activity?) {
        keepScreenOn = false
        dim = false
        MethodChannel(engine.dartExecutor.binaryMessenger, NAME).setMethodCallHandler { call, result ->
            when (call.method) {
                "getDeviceState" -> result.success(deviceState(app))
                "createNoticeChannel" -> {
                    // Quiet: no sound, nothing pops up. Making it again only
                    // renames it; the person's own settings stay.
                    val id = call.argument<String>("id")
                    val name = call.argument<String>("name")
                    if (id != null && name != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        app.getSystemService(NotificationManager::class.java)
                            .createNotificationChannel(NotificationChannel(id, name, NotificationManager.IMPORTANCE_LOW))
                    }
                    result.success(null)
                }
                "enterKiosk" -> {
                    screen()?.let(KioskController::enter)
                    result.success(null)
                }
                "exitKiosk" -> {
                    screen()?.let(KioskController::exit)
                    result.success(null)
                }
                "keepScreenOn" -> {
                    keepScreenOn = call.argument<Boolean>("on") == true
                    screen()?.let(::applyTo)
                    result.success(null)
                }
                "dimScreen" -> {
                    dim = call.argument<Boolean>("dim") == true
                    screen()?.let(::applyTo)
                    result.success(null)
                }
                "waitingPositions" -> {
                    // Off the main thread: the Traccar SDK may be writing.
                    val main = Handler(Looper.getMainLooper())
                    Thread {
                        val n = waitingPositions(app)
                        main.post { result.success(n) }
                    }.start()
                }
                "waitingFixes" -> {
                    val after = call.argument<Number>("after")?.toLong() ?: 0L
                    val main = Handler(Looper.getMainLooper())
                    Thread {
                        val fixes = waitingFixes(app, after)
                        main.post { result.success(fixes) }
                    }.start()
                }
                "openBatteryOptimizationSettings" -> {
                    // Lock task mode silently blocks other apps' activities.
                    val activity = screen()
                    if (activity == null || KioskController.lockTaskState(activity) != "none") {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    try {
                        activity.startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                        result.success(true)
                    } catch (e: RuntimeException) {
                        // No such settings screen on this phone.
                        result.success(false)
                    }
                }
                "deleteNotificationChannel" -> {
                    val id = call.argument<String>("id")
                    if (id != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        app.getSystemService(NotificationManager::class.java)
                            ?.deleteNotificationChannel(id)
                    }
                    result.success(null)
                }
                "openLocationSettings" -> {
                    val activity = screen()
                    if (activity == null || KioskController.lockTaskState(activity) != "none") {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    try {
                        activity.startActivity(Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS))
                        result.success(true)
                    } catch (e: RuntimeException) {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    /**
     * Rows in the Traccar SDK's queue (its file and table names, SDK 1.1.4):
     * positions not sent yet. Only read; null when that is not possible, for
     * example after an SDK update that names them differently.
     */
    private fun waitingPositions(context: Context): Int? =
        readQueue(context, 0) { DatabaseUtils.queryNumEntries(it, "Position").toInt() }

    /**
     * Those positions after [after] (milliseconds), oldest first: where the
     * phone was while nothing could be sent (vehicle-app#186). Null as above.
     */
    private fun waitingFixes(context: Context, after: Long): List<Map<String, Any?>>? =
        readQueue(context, emptyList()) { db ->
            db.rawQuery(
                "SELECT latitude, longitude, time, accuracy, bearing FROM Position " +
                    "WHERE time > ? AND latitude IS NOT NULL AND longitude IS NOT NULL ORDER BY time, id",
                arrayOf(after.toString()),
            ).use { c ->
                val fixes = ArrayList<Map<String, Any?>>(c.count)
                while (c.moveToNext()) {
                    fixes.add(
                        mapOf(
                            "lat" to c.getDouble(0),
                            "lon" to c.getDouble(1),
                            "time" to c.getLong(2),
                            "accuracy" to if (c.isNull(3)) null else c.getDouble(3),
                            "bearing" to if (c.isNull(4)) null else c.getDouble(4),
                        ),
                    )
                }
                fixes
            }
        }

    /** Reads the SDK's queue; [none] before it exists, null when it cannot be read. */
    private fun <T> readQueue(context: Context, none: T, read: (SQLiteDatabase) -> T): T? {
        val file = context.getDatabasePath("tracker.db")
        if (!file.exists()) return none
        return try {
            // Android's own handler deletes a database it finds broken: not
            // from here.
            val keepFile = DatabaseErrorHandler { }
            SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READONLY, keepFile).use(read)
        } catch (e: RuntimeException) {
            null
        }
    }

    private fun deviceState(context: Context): Map<String, Any?> {
        val pm = context.getSystemService(PowerManager::class.java)
        return mapOf(
            "deviceOwner" to KioskController.isDeviceOwner(context),
            "lockTaskState" to KioskController.lockTaskState(context),
            "kioskEnabled" to KioskController.isKioskEnabled(context),
            "ignoringBatteryOptimizations" to (pm?.isIgnoringBatteryOptimizations(context.packageName) ?: false),
            "online" to isOnline(context),
            "appVersion" to appVersion(context),
        )
    }

    /**
     * true: a network that Android checked reaches the internet; false: no
     * network for the internet at all; null: a network Android could not check
     * (some private-APN SIMs and filtered Wi-Fi block its check although
     * uploads work). ACCESS_NETWORK_STATE comes with the Traccar SDK.
     */
    private fun isOnline(context: Context): Boolean? = try {
        val cm = context.getSystemService(ConnectivityManager::class.java)
        val caps = cm?.getNetworkCapabilities(cm.activeNetwork)
        when {
            caps == null || !caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) -> false
            caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) -> true
            else -> null
        }
    } catch (e: RuntimeException) {
        null
    }

    private fun appVersion(context: Context): String? = try {
        context.packageManager.getPackageInfo(context.packageName, 0).versionName
    } catch (e: Exception) {
        null
    }
}
