package org.buspilot.vehicle.car

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.annotation.DrawableRes
import androidx.car.app.model.CarIcon
import androidx.core.graphics.drawable.IconCompat

/**
 * The pictures on the car's screen, sent as pictures and not by their resource
 * number: Android Auto keeps what it loaded by number, also over an update of
 * Crew. The numbers shift when a version adds a picture, and the driver would
 * see the wrong button or arrow (vehicle-app#270).
 */
class CarIcons(private val context: Context) {
    /** Sharp on a dense screen too, and small enough to send every second. */
    private val size = (64 * context.resources.displayMetrics.density).toInt().coerceIn(128, 256)
    private val made = mutableMapOf<Int, CarIcon>()

    fun of(@DrawableRes id: Int): CarIcon = made.getOrPut(id) {
        val picture = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        context.getDrawable(id)!!.run {
            setBounds(0, 0, size, size)
            draw(Canvas(picture))
        }
        CarIcon.Builder(IconCompat.createWithBitmap(picture)).build()
    }
}
