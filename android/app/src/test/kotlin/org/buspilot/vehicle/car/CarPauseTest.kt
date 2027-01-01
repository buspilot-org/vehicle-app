package org.buspilot.vehicle.car

import org.buspilot.vehicle.car.CarPause.Say
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Guidance held back for another navigation app (vehicle-app#257). */
class CarPauseTest {
    private val p = CarPause()
    private fun on(trip: String? = "a") = p.now(trip, offRoute = false, guiding = true)
    private fun off() = p.now("a", offRoute = true, guiding = false)
    private fun lastStop() = p.now("a", offRoute = false, guiding = false)

    @Test fun backWithoutGoogleMapsGoesOnByItself() {
        assertEquals(Say.NOTHING, on())
        assertEquals(Say.NOTHING, off())
        assertEquals(Say.BACK, on())
        assertFalse(p.paused)
        assertEquals(Say.NOTHING, on())
    }

    @Test fun backWithGoogleMapsWaitsForTheDriver() {
        on(); off(); p.mapsOpened()
        assertEquals(Say.BACK_WHILE_MAPS, on())
        assertTrue(p.paused && p.back)
        assertEquals(Say.NOTHING, on())
        assertTrue(p.paused)
        p.goOn()
        assertFalse(p.paused || p.back)
    }

    @Test fun offAgainBeforeTheTap() {
        on(); off(); p.mapsOpened(); on()
        off()
        assertFalse(p.paused || p.back)
        assertEquals(Say.BACK_WHILE_MAPS, on())
    }

    @Test fun theTripEndsOrChanges() {
        on(); off(); p.mapsOpened()
        assertEquals(Say.NOTHING, lastStop())
        assertFalse(p.back)
        on(); off(); p.mapsOpened(); on()
        lastStop()
        assertFalse(p.paused || p.back)
        on(); off(); p.mapsOpened()
        assertEquals(Say.NOTHING, on("b"))
        off()
        assertEquals(Say.NOTHING, on(null))
        assertFalse(p.paused)
    }

    @Test fun googleMapsOnTheRouteDoesNotHoldCrewBack() {
        on(); p.mapsOpened(); off()
        assertEquals(Say.BACK, on())
    }

    @Test fun anotherAppGuides() {
        on(); p.otherAppGuides()
        assertTrue(p.paused)
        assertFalse(p.back)
        on()
        lastStop()
        on()
        assertTrue(p.paused)
        on("b")
        assertFalse(p.paused)
    }
}
