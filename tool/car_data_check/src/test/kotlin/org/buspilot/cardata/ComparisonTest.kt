package org.buspilot.cardata

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ComparisonTest {
    // North at 10 m/s, one fix a second.
    private fun fix(ms: Long, east: Double = 0.0, north: Double = 0.0, bearing: Double? = 0.0, speed: Double? = 10.0) =
        Fix(ms, (ms / 100.0 + north) / METRE, east / METRE, speed, bearing)

    private fun Series.says(part: String) = line(0).let { assertTrue("$it\nshould say: $part", it.contains(part)) }

    private fun Series.saysNothingOf(part: String) = line(0).let { assertTrue("$it\nshould not say: $part", !it.contains(part)) }

    @Test
    fun `a value between two fixes is held against the place in between`() {
        val c = Comparison()
        c.phoneFix(fix(1000, bearing = 350.0))
        c.carFix(fix(1500, east = 4.0, bearing = 5.0))
        c.carSpeed(1700, 11.0)
        c.carDashboard(1700, 12.0)
        c.carCompass(1700, 357.0)
        c.position.saysNothingOf("compared")
        c.phoneFix(fix(2000, bearing = 10.0))
        c.position.says("1 compared, half of them up to 4.0 m off")
        c.speed.says("typically +3.6 km/h")
        c.dashboard.says("typically +7.2 km/h")
        // The phone points north at 1.5 s and to 4 degrees at 1.7 s.
        c.direction.says("typically +5.0°")
        c.compass.says("typically -7.0°")
    }

    @Test
    fun `beside is told from behind`() {
        val c = Comparison()
        c.phoneFix(fix(1000))
        c.carFix(fix(1500, east = -4.0, north = -3.0))
        c.phoneFix(fix(2000))
        c.position.says("half of them up to 5.0 m off")
        c.beside.says("typically -4.0 m")
        c.along.says("typically -3.0 m")
    }

    @Test
    fun `a car that is right but half a second late is behind, not beside`() {
        val c = Comparison()
        c.phoneFix(fix(1000))
        c.carFix(fix(1000).copy(ms = 1500))
        c.phoneFix(fix(2000))
        c.along.says("typically -5.0 m")
        c.beside.says("0.0 m, 90%")
    }

    @Test
    fun `no comparison across a hole in the phone's positions, before the first, or of directions while it stands`() {
        val c = Comparison()
        c.carFix(fix(500))
        c.phoneFix(fix(1000))
        c.carFix(fix(3000, east = 50.0))
        c.phoneFix(fix(9000))
        c.position.saysNothingOf("compared")
        c.phoneFix(fix(10000, speed = 0.5))
        c.carCompass(10500, 90.0)
        c.carSpeed(10500, -2.0)
        c.phoneFix(fix(11000, speed = 0.5))
        c.compass.saysNothingOf("compared")
        // Reversing at 2 m/s.
        c.speed.says("typically +5.4 km/h")
    }

    @Test
    fun `values out of order, older than the last fix, or exactly on one`() {
        val c = Comparison()
        c.phoneFix(fix(1000))
        c.carFix(fix(1800, east = 1.0))
        c.carFix(fix(1200, east = 2.0))
        c.phoneFix(fix(2000))
        c.phoneFix(fix(1400))
        c.position.says("2 compared")
        // The GPS's own fix comes after the combined one that used it.
        c.gpsFix(fix(1990, east = 3.0))
        c.gpsFix(fix(2000, east = 3.0))
        c.phoneGps.says("2 compared, half of them up to 3.0 m off")
    }

    @Test
    fun `without the phone's position nothing piles up`() {
        val c = Comparison()
        c.phoneFix(fix(1000))
        repeat(3 * Comparison.WAITING) { c.carSpeed(1001L, 10.0) }
        c.phoneFix(fix(2000))
        c.speed.says("${3 * Comparison.WAITING} times")
        c.speed.says("; ${Comparison.WAITING} compared")
    }

    @Test
    fun `north is near 359 degrees`() {
        assertEquals(-2.0, turn(1.0, 359.0), 1e-9)
        assertEquals(2.0, turn(359.0, 1.0), 1e-9)
    }

    @Test
    fun `the line says half, most and all, and 90 percent of signed ones`() {
        val (off, signed) = Series("X", " m") to Series("Y", " m", "right")
        for (i in 1..100) {
            off.differs(i.toDouble())
            signed.differs(i - 50.0)
        }
        assertEquals("X: 100 compared, half of them up to 50.0 m off, 95% up to 95.0 m, all up to 100.0 m", off.line(0))
        assertEquals("Y: 100 compared, typically +0.0 m, 90% from -45.0 to +45.0 m, all from -49.0 to +50.0 m (+ is right)", signed.line(0))
    }

    @Test
    fun `how often, and a silence counts as soon as it lasts`() {
        val s = Series("Speed")
        assertEquals("Speed: nothing yet", s.line(0))
        listOf(0L, 1000, 2000, 5000).forEach(s::came)
        assertEquals("Speed: comes, 4 times, every 1.0 s, longest gap 3.0 s", s.line(5500))
        assertEquals("Speed: comes, 4 times, every 1.0 s, longest gap 60.0 s, NOTHING FOR 60.0 s", s.line(65000))
        s.missing("not available now")
        assertTrue(s.line(5500), s.line(5500).startsWith("Speed: not available now, 4 times (1 times without a value)"))
    }

    @Test
    fun `silence before the car is gone is a gap, the time without it is none`() {
        val c = Comparison()
        listOf(0L, 1000, 2000).forEach { c.carSpeed(it, 1.0) }
        c.carGone(12000)
        c.carSpeed(99000, 1.0)
        val line = c.speed.line(99000)
        assertTrue(line, line.contains("longest gap 10.0 s"))
    }

    @Test
    fun `shares and ends, also of more numbers than there is room for`() {
        val small = Spread()
        (1..100).shuffled(java.util.Random(1)).forEach { small.add(it.toDouble()) }
        assertEquals(listOf(5.0, 50.0, 95.0), small.within(0.05, 0.5, 0.95))
        val full = Spread(room = 64)
        (0..99999).forEach { full.add(it.toDouble()) }
        assertEquals(100000, full.count)
        assertEquals(99999.0, full.most, 0.0)
        assertEquals(0.0, full.least, 0.0)
        val (half, most) = full.within(0.5, 0.95)
        assertEquals(50000.0, half, 4000.0)
        assertEquals(95000.0, most, 4000.0)
    }

    private companion object {
        const val METRE = 6371000 * Math.PI / 180
    }
}
