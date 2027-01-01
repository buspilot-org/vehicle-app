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

/** Many numbers in little room: when it gets full, every other one goes; the ends stay. */
class Spread(private val room: Int = 16384) {
    private var kept = DoubleArray(room)
    private var size = 0
    private var every = 1
    var count = 0
        private set
    var least = Double.MAX_VALUE
        private set
    var most = -Double.MAX_VALUE
        private set

    fun add(x: Double) {
        least = minOf(least, x)
        most = maxOf(most, x)
        if (count++ % every != 0) return
        if (size == room) {
            size = room / 2
            for (i in 0 until size) kept[i] = kept[2 * i]
            every *= 2
        }
        kept[size++] = x
    }

    /** For each share, a number that this share of them does not pass. */
    fun within(vararg shares: Double): List<Double> {
        val sorted = kept.copyOf(size).apply { sort() }
        return shares.map { sorted[(ceil(size * it).toInt() - 1).coerceIn(0, size - 1)] }
    }
}

/**
 * What came of one value: whether, how often, and how far from the phone's.
 * With a [way], a difference keeps its sign, and the word says what more means.
 */
class Series(val name: String, private val unit: String = "", private val way: String? = null) {
    private var state = "nothing yet"
    var count = 0
        private set
    private var without = 0
    private var last: Long? = null
    private val gaps = Spread()
    private val differences = Spread()

    fun came(ms: Long) {
        last?.let { gaps.add((ms - it) / 1000.0) }
        last = ms
        count++
        state = "comes"
    }

    /** No value, and why. The time until the next one still counts as a gap. */
    fun missing(why: String) {
        without++
        state = why
    }

    /** The car is gone: a silence before that is a gap, the time until it is back is none. */
    fun gone(ms: Long) {
        last?.let { gaps.add((ms - it) / 1000.0) }
        last = null
    }

    fun differs(by: Double) = differences.add(by)

    /** As of [now]: a value that stopped coming has a gap that still grows. */
    fun line(now: Long): String = buildString {
        append(name).append(": ")
        // A part of another value only has differences.
        if (count > 0 || differences.count == 0) append(state)
        if (count > 0) append(", $count times")
        if (count > 0 && without > 0) append(" ($without times without a value)")
        val silent = last?.let { (now - it) / 1000.0 } ?: 0.0
        if (gaps.count > 0) append(", every ${number(gaps.within(0.5)[0])} s")
        if (count > 0) append(", longest gap ${number(maxOf(silent, if (gaps.count > 0) gaps.most else 0.0))} s")
        if (silent > 5) append(", NOTHING FOR ${number(silent)} s")
        if (differences.count > 0) {
            if (count > 0) append("; ")
            append("${differences.count} compared, ")
            if (way == null) {
                val (half, most) = differences.within(0.5, 0.95)
                append("half of them up to ${number(half)}$unit off, 95% up to ${number(most)}$unit, all up to ${number(differences.most)}$unit")
            } else {
                val (low, middle, high) = differences.within(0.05, 0.5, 0.95)
                append("typically ${signed(middle)}$unit, 90% from ${signed(low)} to ${signed(high)}$unit, all from ${signed(differences.least)} to ${signed(differences.most)}$unit (+ is $way)")
            }
        }
    }
}

/** A place with what came along; null: not given. */
data class Fix(val ms: Long, val lat: Double, val lon: Double, val speed: Double? = null, val bearing: Double? = null) {
    /** Where it drives to; null while it stands: it does not know then. */
    val movesTo get() = bearing?.takeIf { (speed ?: 0.0) >= 3 }
}

/**
 * The car's values against the phone's. The phone has a fix about once a
 * second, and a bus drives 10 m in that time: so a value is held against the
 * place in between two fixes, and waits for the later one if need be. The
 * phone's fixes have the time they were measured at, the car's values only the
 * time they came: a late one shows up as "behind".
 */
class Comparison {
    private class Waiting(val ms: Long, val check: (Fix) -> Unit)

    private val waiting = mutableListOf<Waiting>()

    /** The phone's last fixes: values do not always come in order. */
    private val fixes = ArrayDeque<Fix>()

    val phone = Series("Phone, combined position (what Crew uses)")
    val phoneGps = Series("Phone, its GPS alone", " m")
    val speed = Series("Car, speed", " km/h", "the car faster")
    val dashboard = Series("Car, speed on the dashboard", " km/h", "the car faster")
    val position = Series("Car, position", " m")

    /**
     * The same split by where the phone drives to: beside it, the car is off;
     * ahead or behind, one of the two is late.
     */
    val beside = Series("  of that, to the side", " m", "right")
    val along = Series("  of that, along the way", " m", "the car ahead")
    val direction = Series("Car, direction", "°", "clockwise")
    val compass = Series("Car, compass", "°", "clockwise")
    val ofCar = listOf(speed, dashboard, position, direction, compass)
    private val all = listOf(phone, phoneGps, speed, dashboard, position, beside, along, direction, compass)

    fun lines(now: Long) = all.map { it.line(now) }

    fun phoneFix(fix: Fix) {
        val last = fixes.lastOrNull()
        // Out of order: nothing new to hold against.
        if (last != null && fix.ms <= last.ms) return
        phone.came(fix.ms)
        fixes.addLast(fix)
        if (fixes.size > FIXES) fixes.removeFirst()
        val ready = waiting.filter { it.ms <= fix.ms }
        waiting.removeAll(ready)
        ready.forEach { compare(it.ms, it.check) }
    }

    fun gpsFix(fix: Fix) {
        phoneGps.came(fix.ms)
        at(fix.ms) { phoneGps.differs(metres(it, fix)) }
    }

    fun carFix(fix: Fix) {
        position.came(fix.ms)
        at(fix.ms) { p ->
            val off = metres(p, fix)
            position.differs(off)
            val to = p.movesTo ?: return@at
            val away = Math.toRadians(turn(to, bearing(p, fix)))
            beside.differs(off * sin(away))
            along.differs(off * cos(away))
        }
        if (fix.bearing == null) direction.missing("not with the position") else turned(direction, fix.ms, fix.bearing)
    }

    fun carSpeed(ms: Long, metresPerSecond: Double) = drove(speed, ms, metresPerSecond)

    fun carDashboard(ms: Long, metresPerSecond: Double) = drove(dashboard, ms, metresPerSecond)

    fun carCompass(ms: Long, degrees: Double) = turned(compass, ms, degrees)

    fun carGone(ms: Long) = ofCar.forEach { it.gone(ms) }

    private fun drove(series: Series, ms: Long, metresPerSecond: Double) {
        series.came(ms)
        // A car may count backwards in reverse, a phone does not.
        at(ms) { p -> p.speed?.let { series.differs((abs(metresPerSecond) - it) * 3.6) } }
    }

    private fun turned(series: Series, ms: Long, degrees: Double) {
        series.came(ms)
        at(ms) { p -> p.movesTo?.let { series.differs(turn(it, degrees)) } }
    }

    private fun at(ms: Long, check: (Fix) -> Unit) {
        if (ms <= (fixes.lastOrNull()?.ms ?: Long.MIN_VALUE)) return compare(ms, check)
        // Without the phone's position, nothing piles up.
        if (waiting.size >= WAITING) waiting.removeAt(0)
        waiting.add(Waiting(ms, check))
    }

    private fun compare(ms: Long, check: (Fix) -> Unit) {
        val i = fixes.indexOfFirst { it.ms >= ms }
        if (i < 0) return
        val after = fixes[i]
        if (after.ms == ms) return check(after)
        val before = fixes.getOrNull(i - 1) ?: return
        // In a hole of the phone's positions nobody knows where it was.
        if (after.ms - before.ms <= NEAR_MS) check(between(before, after, ms))
    }

    companion object {
        private const val NEAR_MS = 3000L
        private const val FIXES = 20
        const val WAITING = 1000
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

private fun number(x: Double) = String.format(Locale.ROOT, "%.1f", x)

private fun signed(x: Double) = String.format(Locale.ROOT, "%+.1f", x)
