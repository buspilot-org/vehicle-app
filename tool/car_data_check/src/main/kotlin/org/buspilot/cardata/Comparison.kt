package org.buspilot.cardata

import java.util.Locale
import kotlin.math.abs
import kotlin.math.asin
import kotlin.math.atan2
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

// Nothing of Android here: tested in ComparisonTest. All times are
// milliseconds of a clock that only goes forward.

/** What came of one value: whether, how often, and how far from the phone's. */
class Series(val name: String, private val unit: String = "") {
    /** The last thing heard. */
    var state = "nothing yet"
        private set
    var count = 0
        private set
    private var last: Long? = null
    private val gaps = mutableListOf<Double>()
    private val differences = mutableListOf<Double>()

    fun came(ms: Long) {
        last?.let { gaps.add((ms - it) / 1000.0) }
        last = ms
        count++
        state = "comes"
    }

    /** No value, and why. The time until the next one still counts as a gap. */
    fun missing(why: String) {
        state = why
    }

    /** The car is gone: the time until it is back is no gap. */
    fun gone() {
        last = null
    }

    fun differs(by: Double) {
        differences.add(by)
    }

    val line: String
        get() = buildString {
            append(name)
            if (count == 0 && differences.isNotEmpty()) append(":") else append(": $state")
            if (count > 0) append(", $count times")
            if (gaps.isNotEmpty()) append(", every ${number(gaps.within(0.5))} s, longest gap ${number(gaps.max())} s")
            if (differences.isNotEmpty()) {
                append(if (count > 0) "; away from the phone's: " else " ").append("half of them up to ${number(differences.within(0.5))}$unit")
                append(", 95% up to ${number(differences.within(0.95))}$unit, all up to ${number(differences.max())}$unit")
            }
        }
}

/** A place with what came along; null: not given. */
data class Fix(val ms: Long, val lat: Double, val lon: Double, val speed: Double? = null, val bearing: Double? = null) {
    /** Where it drives to; null while it stands: it does not know then. */
    val movesTo get() = bearing?.takeIf { (speed ?: 0.0) >= 3 }
}

/**
 * The car's values against the phone's at the same moment. The phone has a fix
 * about once a second, and a bus drives 10 m in that time: so a value waits for
 * the phone's next fix and is held against the place in between.
 */
class Comparison {
    private class Waiting(val ms: Long, val check: (Fix) -> Unit)

    private val waiting = ArrayDeque<Waiting>()
    private var before: Fix? = null

    val phone = Series("Phone, combined position (what Crew uses)")
    val phoneGps = Series("Phone, its GPS alone", " m")
    val position = Series("Car, position", " m")

    /**
     * The same split by where the phone drives to: beside it, the car is off;
     * ahead or behind, one of the two is late.
     */
    val beside = Series("  of that, to the side", " m")
    val along = Series("  of that, ahead or behind", " m")
    val direction = Series("Car, direction", "°")
    val speed = Series("Car, speed", " km/h")
    val compass = Series("Car, compass", "°")
    val ofCar = listOf(speed, position, direction, compass)
    val all = listOf(phone, phoneGps, speed, position, beside, along, direction, compass)

    fun phoneFix(fix: Fix) {
        val last = before
        // Out of order: nothing to hold against.
        if (last != null && fix.ms <= last.ms) return
        phone.came(fix.ms)
        before = fix
        while (waiting.isNotEmpty() && waiting.first().ms <= fix.ms) {
            val w = waiting.removeFirst()
            if (last != null && w.ms >= last.ms && fix.ms - last.ms <= NEAR_MS) w.check(between(last, fix, w.ms))
        }
    }

    fun gpsFix(fix: Fix) {
        phoneGps.came(fix.ms)
        at(fix.ms) { phoneGps.differs(metres(it, fix)) }
    }

    fun carFix(fix: Fix) {
        position.came(fix.ms)
        at(fix.ms) { p ->
            position.differs(metres(p, fix))
            val to = p.movesTo ?: return@at
            val away = Math.toRadians(turn(to, bearing(p, fix)))
            beside.differs(abs(metres(p, fix) * sin(away)))
            along.differs(abs(metres(p, fix) * cos(away)))
        }
        if (fix.bearing == null) direction.missing("not with the position") else turned(direction, fix.ms, fix.bearing)
    }

    fun carSpeed(ms: Long, metresPerSecond: Double) {
        speed.came(ms)
        at(ms) { p -> p.speed?.let { speed.differs(abs(it - metresPerSecond) * 3.6) } }
    }

    fun carCompass(ms: Long, degrees: Double) = turned(compass, ms, degrees)

    fun carGone() = ofCar.forEach(Series::gone)

    private fun turned(series: Series, ms: Long, degrees: Double) {
        series.came(ms)
        at(ms) { p -> p.movesTo?.let { series.differs(abs(turn(it, degrees))) } }
    }

    private fun at(ms: Long, check: (Fix) -> Unit) {
        // Without the phone's position, nothing piles up.
        if (waiting.size >= MOST_WAITING) waiting.removeFirst()
        val i = waiting.indexOfLast { it.ms <= ms }
        waiting.add(i + 1, Waiting(ms, check))
    }

    private companion object {
        const val NEAR_MS = 3000L
        const val MOST_WAITING = 1000
    }
}

/** From [a] to [b] the short way, in degrees: -180 to 180. */
fun turn(a: Double, b: Double): Double = ((b - a) % 360 + 540) % 360 - 180

fun between(a: Fix, b: Fix, ms: Long): Fix {
    val t = (ms - a.ms).toDouble() / (b.ms - a.ms)
    fun mix(x: Double?, y: Double?) = if (x == null || y == null) null else x + (y - x) * t
    return Fix(
        ms, a.lat + (b.lat - a.lat) * t, a.lon + (b.lon - a.lon) * t, mix(a.speed, b.speed),
        if (a.bearing == null || b.bearing == null) null else (a.bearing + turn(a.bearing, b.bearing) * t + 360) % 360,
    )
}

fun metres(a: Fix, b: Fix): Double {
    fun half(x: Double, y: Double) = sin(Math.toRadians(y - x) / 2).pow(2)
    return 2 * 6371000 * asin(sqrt(half(a.lat, b.lat) + cos(Math.toRadians(a.lat)) * cos(Math.toRadians(b.lat)) * half(a.lon, b.lon)))
}

/** From [a] to [b], in degrees from north; for short ways. */
fun bearing(a: Fix, b: Fix): Double = Math.toDegrees(atan2((b.lon - a.lon) * cos(Math.toRadians(a.lat)), b.lat - a.lat))

/** So much that this [share] of the values is not above it. */
private fun List<Double>.within(share: Double) = sorted()[(ceil(size * share).toInt() - 1).coerceIn(indices)]

private fun number(x: Double) = String.format(Locale.ROOT, "%.1f", x)
