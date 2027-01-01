package org.buspilot.vehicle.car

import android.util.Log
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * What the car's screen shows now, as lib/src/car_auto/car_view.dart decides
 * it. Nothing is worked out here.
 */
class CarTrip(private val m: Map<*, *>) {
    val title = text("title")
    val text = text("text")

    /** To the next stop, on the way there; null: only [title] and [text]. */
    val metres = (m["metres"] as? Number)?.toDouble()
    val arrives = (m["arrives"] as? Number)?.toLong()

    /** The turns before that stop: the next one, and a second one where it follows at once. */
    val turns = (m["turns"] as? List<*>).orEmpty().mapNotNull { (it as? Map<*, *>)?.let(::CarTurn) }

    /** The next stop with its departure time. */
    val stop = text("stop")
    val stopName = text("stopName")

    /** The same with the time first: under a turn the car cuts it to one line. */
    val stopUnderTurn = text("stopUnderTurn")

    /** Crew guides now: other navigation apps in the car make way. */
    val guiding = m["guiding"] == true
    val trip = m["trip"] as? String

    /** Off the usual route; [wayBack] is where a map app should lead ("lat,lon"). */
    val offRoute = m["offRoute"] == true
    val wayBack = m["wayBack"] as? String

    /** "start": the demo drive can be started; "end": it is on. */
    val demo = m["demo"] as? String

    val line = m["line"] as? String
    val stops = m["stops"] as? String
    val lat = (m["lat"] as? Number)?.toDouble()
    val lon = (m["lon"] as? Number)?.toDouble()
    val heading = (m["heading"] as? Number)?.toDouble()

    /** south, west, north, east of the trip. */
    val bounds = (m["bounds"] as? List<*>)?.map { (it as Number).toDouble() }

    /** How the map follows the bus. */
    val view = (m["view"] as? Map<*, *>)?.let(::CarView)

    val styleLight = text("styleLight")
    val styleDark = text("styleDark")

    /** The fixed texts of the screen, in the app's language. */
    fun label(key: String) = ((m["labels"] as? Map<*, *>)?.get(key) as? String).orEmpty()

    private fun text(key: String) = (m[key] as? String).orEmpty()
}

/** As `MapViewMode` in lib/src/map/map_view_mode.dart. */
class CarView(m: Map<*, *>) {
    val name = m["name"] as String
    val zoom = (m["zoom"] as Number).toDouble()
    val pitch = (m["pitch"] as Number).toDouble()

    /** How far below the middle the bus sits, as a part of the map's height. */
    val ahead = (m["ahead"] as Number).toDouble()

    /** The map turns with the bus. */
    val turns = m["turns"] == true
}

class CarTurn(m: Map<*, *>) {
    val metres = (m["metres"] as Number).toDouble()
    val kind = m["kind"] as String
    val text = m["text"] as String

    /** The same with about how far it is, for the notification. */
    val soon = m["soon"] as String
}

/** The latest [CarTrip] from the Dart side, for the car's screen. */
object CarTripFeed {
    private const val NAME = "org.buspilot.vehicle/carTrip"

    /** Null until Dart has said something. */
    var now: CarTrip? = null
        private set
    var onChange: (() -> Unit)? = null
    private var channel: MethodChannel? = null

    fun register(engine: FlutterEngine) {
        val new = MethodChannel(engine.dartExecutor.binaryMessenger, NAME)
        channel = new
        new.setMethodCallHandler { call, result ->
            if (call.method == "show") {
                result.success(null)
                // On its way while the car was unplugged: old by the next time.
                val tell = onChange ?: return@setMethodCallHandler
                now = CarTrip(call.arguments as Map<*, *>)
                tell()
                if (demoWanted) startDemo {}
            } else {
                result.notImplemented()
            }
        }
    }

    /** Asked for before Dart was there. */
    private var demoWanted = false

    /** Plays the demo drive (vehicle-app#257); [no] says why it cannot, null when nobody knows. */
    fun startDemo(no: (String?) -> Unit) {
        val unknown = { why: String ->
            Log.w("CrewCar", "demo drive: $why")
            no(null)
        }
        val to = channel
        demoWanted = to == null
        if (to == null) return
        to.invokeMethod(
            "startDemo", null,
            object : MethodChannel.Result {
                override fun success(result: Any?) {
                    (result as? String)?.let(no)
                }

                override fun error(code: String, message: String?, details: Any?) = unknown("$code $message")
                override fun notImplemented() = unknown("not listening")
            },
        )
    }

    fun endDemo() {
        channel?.invokeMethod("endDemo", null)
    }

    /** The map's next view (vehicle-app#266); [named] gets its name once it is chosen. */
    fun nextView(named: (String) -> Unit) {
        channel?.invokeMethod(
            "nextView", null,
            object : MethodChannel.Result {
                override fun success(result: Any?) {
                    (result as? String)?.let(named)
                }

                override fun error(code: String, message: String?, details: Any?) {
                    Log.w("CrewCar", "next view: $code $message")
                }

                override fun notImplemented() = Unit
            },
        )
    }

    /** The car or the engine is gone, and with it what was known. */
    fun ended() {
        now = null
        demoWanted = false
        onChange?.invoke()
    }

    fun engineGone() {
        channel = null
        ended()
    }
}
