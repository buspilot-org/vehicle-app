package org.buspilot.cardata

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ComparisonTest {
    // North at 10 m/s, one fix a second.
    private fun fix(ms: Long, metresEast: Double = 0.0, bearing: Double? = 0.0, speed: Double? = 10.0) =
        Fix(ms, ms / 100.0 / METRE, metresEast / METRE, speed, bearing)

    @Test
    fun `a value between two fixes is held against the place in between`() {
        val c = Comparison()
        c.phoneFix(fix(1000))
        c.carFix(fix(1500, metresEast = 4.0))
        c.carSpeed(1700, 11.0)
        assertFalse(c.position.line.contains("away"))
        c.phoneFix(fix(2000))
        assertTrue(c.position.line, c.position.line.contains("all up to 4.0 m"))
        assertTrue(c.speed.line, c.speed.line.contains("all up to 3.6 km/h"))
        assertTrue(c.direction.line, c.direction.line.contains("all up to 0.0°"))
    }

    @Test
    fun `no comparison across a hole in the phone's positions, or while it stands`() {
        val c = Comparison()
        c.phoneFix(fix(1000))
        c.carFix(fix(3000, metresEast = 50.0))
        c.phoneFix(fix(9000))
        assertFalse(c.position.line.contains("away"))
        c.phoneFix(fix(10000, speed = 0.5))
        c.carCompass(10500, 90.0)
        c.phoneFix(fix(11000, speed = 0.5))
        assertEquals("Car, compass: comes, 1 times", c.compass.line)
    }

    @Test
    fun `beside is told from ahead or behind`() {
        val c = Comparison()
        c.phoneFix(fix(1000))
        c.carFix(fix(1500, metresEast = 4.0).let { it.copy(lat = it.lat - 3 / METRE) })
        c.phoneFix(fix(2000))
        assertTrue(c.position.line, c.position.line.contains("all up to 5.0 m"))
        assertEquals("  of that, to the side: half of them up to 4.0 m, 95% up to 4.0 m, all up to 4.0 m", c.beside.line)
        assertTrue(c.along.line, c.along.line.contains("all up to 3.0 m"))
    }

    @Test
    fun `north is near 359 degrees`() {
        assertEquals(-2.0, turn(1.0, 359.0), 1e-9)
        assertEquals(2.0, turn(359.0, 1.0), 1e-9)
        assertEquals(0.0, between(Fix(0, 0.0, 0.0, bearing = 350.0), Fix(10, 0.0, 0.0, bearing = 10.0), 5).bearing!!, 1e-9)
    }

    @Test
    fun `how often, and the time without the car is no gap`() {
        val s = Series("Speed")
        listOf(0L, 1000, 2000, 5000).forEach(s::came)
        assertEquals("Speed: comes, 4 times, every 1.0 s, longest gap 3.0 s", s.line)
        s.gone()
        s.came(99000)
        assertTrue(s.line, s.line.contains("longest gap 3.0 s"))
        s.missing("not available now")
        assertTrue(s.line, s.line.startsWith("Speed: not available now, 5 times"))
        assertEquals("X: nothing yet", Series("X").line)
    }

    @Test
    fun `values that come in another order, and without the phone's position, do no harm`() {
        val c = Comparison()
        c.phoneFix(fix(1000))
        c.carFix(fix(1800, metresEast = 1.0))
        c.carFix(fix(1200, metresEast = 2.0))
        c.phoneFix(fix(1500))
        assertTrue(c.position.line, c.position.line.contains("all up to 2.0 m"))
        c.phoneFix(fix(1400))
        c.phoneFix(fix(2000))
        assertTrue(c.position.line, c.position.line.contains("half of them up to 1.0 m"))
        repeat(5000) { c.carSpeed(3000L + it, 1.0) }
        assertEquals(5000, c.speed.count)
    }

    private companion object {
        const val METRE = 6371000 * Math.PI / 180
    }
}
