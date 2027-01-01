package org.buspilot.vehicle.car

import org.junit.Assert.assertEquals
import org.junit.Test

class TurnBetweenTest {
    @Test
    fun `takes the shorter way, also over north`() {
        for ((from, to, turn) in listOf(
            Triple(80.0, 100.0, 20.0), Triple(350.0, 10.0, 20.0), Triple(10.0, 350.0, -20.0),
            Triple(0.0, 0.0, 0.0), Triple(370.0, 20.0, 10.0), Triple(-10.0, 10.0, 20.0),
        )) {
            assertEquals("$from to $to", turn, turnBetween(from, to), 1e-9)
        }
    }
}
