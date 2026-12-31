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
    private val made = mutableMapOf<Int, CarIcon>()

    fun of(@DrawableRes id: Int): CarIcon = made.getOrPut(id) {
        val picture = Bitmap.createBitmap(SIZE, SIZE, Bitmap.Config.ARGB_8888)
        context.getDrawable(id)!!.run {
            setBounds(0, 0, SIZE, SIZE)
            draw(Canvas(picture))
        }
        CarIcon.Builder(IconCompat.createWithBitmap(picture)).build()
    }

    private companion object {
        /** Sharp also on a large screen, and small enough to send every second. */
        const val SIZE = 128
    }
}
