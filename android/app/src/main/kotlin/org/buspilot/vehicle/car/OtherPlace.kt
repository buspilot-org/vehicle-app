package org.buspilot.vehicle.car

import android.os.SystemClock
import androidx.car.app.AppManager
import androidx.car.app.CarContext
import androidx.car.app.CarToast
import androidx.car.app.model.Action
import androidx.car.app.model.Alert
import androidx.car.app.model.AlertCallback
import androidx.car.app.model.CarText
import org.buspilot.vehicle.R

/**
 * Another place asked for in the car, by voice or from another app
 * (vehicle-app#257): Crew guides along the trip only, and offers Google Maps
 * on the phone. The trip goes on, and nothing is passed on by itself.
 */
class OtherPlace(private val car: CarContext, private val mapsOpened: () -> Unit) {
    private class Asked(val to: String?) {
        val at = SystemClock.elapsedRealtime()
        var said = false
    }

    private var asked: Asked? = null
    private var alerts = 0

    /** The message comes with the next template that the car shows. */
    val waiting get() = asked != null

    fun ask(uri: String?) {
        asked = Asked(NavRequest.destination(uri))
    }

    /** After a template with the map has reached the car. */
    fun tell(guiding: Boolean, narrow: Boolean) {
        val request = asked ?: return
        asked = null
        if (SystemClock.elapsedRealtime() - request.at > KEPT) return
        // Alerts came with this version.
        if (car.carAppApiLevel < 5) return sayShort(request)
        val alert = Alert.Builder(++alerts, CarText.create(car.text(R.string.other_place_title)), if (guiding && !narrow) 10_000L else 30_000L)
            .setSubtitle(CarText.create(car.text(R.string.other_place_text)))
            .setCallback(object : AlertCallback {
                override fun onCancel(reason: Int) {
                    if (reason != AlertCallback.REASON_NOT_SUPPORTED) return
                    // The button comes once the car can show it.
                    sayShort(request)
                    if (asked == null) asked = request
                }

                override fun onDismiss() = Unit
            })
        if (GoogleMaps.allowed(car)) {
            alert.addAction(Action.Builder().setTitle(car.text(R.string.google_maps)).setOnClickListener { openMaps(request.to) }.build())
        }
        car.getCarService(AppManager::class.java).showAlert(alert.build())
        // Unseen in the small tile, until the driver opens Crew.
        if (narrow) sayShort(request)
    }

    /**
     * It is on the phone, so look there only when it is safe (vehicle-app#283).
     * Its ways are for cars: a large bus may not fit.
     */
    fun openMaps(to: String?) = GoogleMaps.open(car, to) { why ->
        if (why == null) mapsOpened()
        CarToast.makeText(car, car.text(why ?: R.string.google_maps_on_phone), CarToast.LENGTH_LONG).show()
    }

    private fun sayShort(request: Asked) {
        if (request.said) return
        request.said = true
        CarToast.makeText(car, car.text(R.string.other_place_title), CarToast.LENGTH_LONG).show()
    }

    private companion object {
        const val KEPT = 60_000L
    }
}

/** In the language of Crew's other texts: the car keeps the one it connected with. */
internal fun CarContext.text(id: Int): String = applicationContext.getString(id)
