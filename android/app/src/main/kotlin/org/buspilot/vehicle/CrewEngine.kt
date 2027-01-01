package org.buspilot.vehicle

import android.app.Activity
import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.EventChannel
import org.buspilot.vehicle.car.CarGuide
import org.buspilot.vehicle.car.CarTripFeed
import org.buspilot.vehicle.device.ConnectionBack
import org.buspilot.vehicle.device.DeviceChannel
import org.buspilot.vehicle.device.DrivePosition
import org.buspilot.vehicle.device.OwnPosition

/**
 * The app's Flutter engine: one for the phone's screen and the car's
 * (vehicle-app#254), so that both show the same shift and trip. Whoever comes
 * first starts it, and it ends with the last one: on a phone without a car it
 * lives as long as its screen, as before.
 *
 * Everything here runs on the main thread.
 */
object CrewEngine {
    private const val CAR_SHOWN = "org.buspilot.vehicle/carShown"
    private const val CAR_IN_FRONT = "org.buspilot.vehicle/carInFront"

    private var engine: FlutterEngine? = null
    private var connectionBack: ConnectionBack? = null
    private var ownPosition: OwnPosition? = null
    private var drivePosition: DrivePosition? = null
    private var carPosition: OwnPosition? = null

    /** The phone's screens that use the engine, the newest last. */
    private val screens = mutableListOf<Activity>()

    /** How many car screens show Crew. */
    private var cars = 0
    private var carEvents: EventChannel.EventSink? = null

    /** How many of them are in front, not behind another app of the car. */
    private var carsInFront = 0
    private var frontEvents: EventChannel.EventSink? = null

    /** The engine for a phone screen that opens. */
    fun open(activity: FlutterActivity): FlutterEngine {
        screens.remove(activity)
        screens.add(activity)
        // `flutter run` passes its options with the activity.
        return engine ?: start(activity, activity.flutterEngineFlags.toTypedArray())
    }

    /** That screen lets go of the engine. */
    fun closed(activity: Activity) {
        screens.remove(activity)
    }

    /** Whether nobody but [activity] uses the engine: it ends with it. */
    fun endsWith(activity: Activity): Boolean = cars == 0 && screens.all { it === activity }

    /**
     * A car screen shows Crew; once for each [carGone]. Flutter loads in the
     * background: the car gives up on an app that blocks the main thread for
     * a few seconds.
     */
    fun carShows(context: Context) {
        val app = context.applicationContext
        cars++
        tellCar()
        if (engine != null) return
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(app)
        loader.ensureInitializationCompleteAsync(app, null, Handler(Looper.getMainLooper())) {
            // The car may be gone, or the phone's screen open, by now.
            if (cars > 0 && engine == null) start(app)
        }
    }

    fun carGone() {
        if (cars == 0) return
        cars--
        tellCar()
        if (cars == 0) CarTripFeed.ended()
        if (cars == 0 && screens.isEmpty()) engine?.destroy()
    }

    private fun tellCar() {
        carEvents?.success(cars > 0)
    }

    /** A car screen with Crew comes to the front, or goes behind another app or away. */
    fun carInFront(front: Boolean) {
        carsInFront = (carsInFront + if (front) 1 else -1).coerceAtLeast(0)
        frontEvents?.success(carsInFront > 0)
    }

    private fun start(context: Context, flags: Array<String>? = null): FlutterEngine {
        val app = context.applicationContext
        // Also registers the plugins.
        val new = FlutterEngine(app, flags)
        engine = new
        DeviceChannel.register(new, app) { screens.lastOrNull() }
        connectionBack = ConnectionBack.register(new, app)
        ownPosition = OwnPosition.register(new, app)
        drivePosition = DrivePosition.register(new, app)
        carPosition = OwnPosition.register(new, app, OwnPosition.CAR)
        CarTripFeed.register(new)
        CarGuide.clearOld(app)
        EventChannel(new.dartExecutor.binaryMessenger, CAR_SHOWN).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    carEvents = events
                    tellCar()
                }

                override fun onCancel(arguments: Any?) {
                    carEvents = null
                }
            },
        )
        EventChannel(new.dartExecutor.binaryMessenger, CAR_IN_FRONT).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    frontEvents = events
                    events.success(carsInFront > 0)
                }

                override fun onCancel(arguments: Any?) {
                    frontEvents = null
                }
            },
        )
        new.addEngineLifecycleListener(
            object : FlutterEngine.EngineLifecycleListener {
                override fun onPreEngineRestart() = Unit

                override fun onEngineWillDestroy() = ended()
            },
        )
        new.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        return new
    }

    private fun ended() {
        connectionBack?.stop()
        connectionBack = null
        ownPosition?.stop()
        ownPosition = null
        drivePosition?.stop()
        drivePosition = null
        carPosition?.stop()
        carPosition = null
        CarTripFeed.engineGone()
        carEvents = null
        frontEvents = null
        engine = null
    }
}
