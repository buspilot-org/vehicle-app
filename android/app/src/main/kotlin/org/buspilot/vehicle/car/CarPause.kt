package org.buspilot.vehicle.car

/**
 * When Crew holds its guidance back for another navigation app
 * (vehicle-app#257). No Android classes, so that it is tested on the computer.
 */
class CarPause {
    enum class Say { NOTHING, BACK, BACK_WHILE_MAPS }

    /** Until the driver goes on, or the trip ends. */
    var paused = false
        private set

    /** [paused] because the bus is back on the route while Google Maps may still guide. */
    var back = false
        private set

    /** Google Maps opened while the bus was off the route: it may guide now. */
    private var withMaps = false
    private var trip: String? = null
    private var off = false

    /** The trip as it is now; the answer is what the driver should hear. */
    fun now(trip: String?, offRoute: Boolean, guiding: Boolean): Say {
        if (trip != this.trip) goOn()
        val cameBack = trip != null && trip == this.trip && off && !offRoute && guiding
        this.trip = trip
        off = offRoute
        if (back && offRoute) {
            // Off it again, before the driver went on.
            goOn()
            withMaps = true
        } else if (back && !guiding) {
            goOn()
        }
        if (!cameBack) return Say.NOTHING
        if (!withMaps) return Say.BACK
        withMaps = false
        paused = true
        back = true
        return Say.BACK_WHILE_MAPS
    }

    fun mapsOpened() {
        if (off) withMaps = true
    }

    fun otherAppGuides() {
        paused = true
    }

    fun goOn() {
        paused = false
        back = false
        withMaps = false
    }
}
