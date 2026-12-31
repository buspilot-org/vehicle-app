package org.buspilot.vehicle.car

import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.util.Log
import androidx.car.app.CarContext
import androidx.car.app.model.CarIcon
import androidx.car.app.model.DateTimeWithZone
import androidx.car.app.model.Distance
import androidx.car.app.navigation.NavigationManager
import androidx.car.app.navigation.NavigationManagerCallback
import androidx.car.app.navigation.model.Destination
import androidx.car.app.navigation.model.Maneuver
import androidx.car.app.navigation.model.Step
import androidx.car.app.navigation.model.TravelEstimate
import androidx.car.app.navigation.model.Trip
import androidx.car.app.notification.CarAppExtender
import androidx.car.app.notification.CarPendingIntent
import androidx.core.app.NotificationChannelCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.graphics.drawable.IconCompat
import org.buspilot.vehicle.R
import java.util.TimeZone
import kotlin.math.ceil
import kotlin.math.roundToInt

/** Rounded as a driver reads it: 340 m, 1.2 km. */
fun carDistance(metres: Double): Distance =
    if (metres >= 995) Distance.create((metres / 100).roundToInt() / 10.0, Distance.UNIT_KILOMETERS_P1)
    else Distance.create((metres.coerceAtLeast(0.0) / 10).roundToInt() * 10.0, Distance.UNIT_METERS)

/**
 * Tells the car what Crew guides to: for the screen behind the steering
 * wheel, and as a notification while another app is on the car's screen.
 * Gives way when another navigation app starts guiding.
 */
class CarGuide(private val car: CarContext, private val changed: () -> Unit) : NavigationManagerCallback {
    private val nav = car.getCarService(NavigationManager::class.java)
    private val notifications = NotificationManagerCompat.from(car)
    private var guiding = false

    /** The car was told that there is no way to show now. */
    private var waiting = false
    private var trip: CarTrip? = null
    private var noted: Pair<String, String>? = null

    /** The car ended the guidance (another app guides now); until the driver goes on, or the trip ends. */
    var paused = false
        private set

    init {
        nav.setNavigationManagerCallback(this)
    }

    fun show(t: CarTrip?) {
        if (t?.trip != trip?.trip) paused = false
        trip = t
        if (t == null || !t.guiding) return stop()
        if (paused) return
        if (!guiding) {
            guiding = true
            nav.navigationStarted()
            waiting = false
        }
        tell(t)
    }

    fun goOn() {
        paused = false
        show(trip)
        changed()
    }

    override fun onStopNavigation() {
        if (!guiding) return
        guiding = false
        paused = true
        forgetNote()
        changed()
    }

    private fun stop() {
        if (!guiding) return
        guiding = false
        nav.navigationEnded()
        forgetNote()
    }

    fun close() {
        stop()
        forgetNote()
        nav.clearNavigationManagerCallback()
    }

    /** The turns told now and the stop, in order, and how far each is. */
    fun steps(t: CarTrip, metres: Double): List<Pair<Step, Double>> {
        val stop = t.stop.ifEmpty { t.title }
        return t.turns.map { turn ->
            val (type, icon) = when (turn.kind) {
                "left" -> Maneuver.TYPE_TURN_NORMAL_LEFT to R.drawable.car_left
                "sharpLeft" -> Maneuver.TYPE_TURN_SHARP_LEFT to R.drawable.car_sharp_left
                "right" -> Maneuver.TYPE_TURN_NORMAL_RIGHT to R.drawable.car_right
                "sharpRight" -> Maneuver.TYPE_TURN_SHARP_RIGHT to R.drawable.car_sharp_right
                else -> Maneuver.TYPE_U_TURN_RIGHT to R.drawable.car_around
            }
            // The stop and its time stay in view.
            step("${turn.text}\n$stop", type, icon) to turn.metres
        } + (step(stop, Maneuver.TYPE_DESTINATION, R.drawable.car_stop) to metres)
    }

    private fun step(text: String, type: Int, icon: Int) = Step.Builder(text)
        .setManeuver(Maneuver.Builder(type).setIcon(CarIcon.Builder(IconCompat.createWithResource(car, icon)).build()).build())
        .build()

    /** The time left is left out on purpose: no countdown. */
    private fun estimate(metres: Double, arrives: Long): TravelEstimate =
        TravelEstimate.Builder(carDistance(metres), DateTimeWithZone.create(arrives, TimeZone.getDefault()))
            .setRemainingTimeSeconds(TravelEstimate.REMAINING_TIME_UNKNOWN).build()

    private fun tell(t: CarTrip) {
        val metres = t.metres
        val arrives = t.arrives
        if (metres != null && arrives != null) {
            val b = Trip.Builder().addDestination(Destination.Builder().setName(t.stopName.ifEmpty { "–" }).build(), estimate(metres, arrives))
            for ((step, far) in steps(t, metres)) b.addStep(step, estimate(far, arrives))
            nav.updateTrip(b.build())
            waiting = false
        } else if (!waiting) {
            // At a stop, or off the line: else the last distance would stay.
            nav.updateTrip(Trip.Builder().setLoading(true).build())
            waiting = true
        }
        // Near a turn, it comes first: another app is in front then.
        val turn = t.turns.firstOrNull()?.takeIf { it.metres < NEAR }
        if (turn == null) note(t.title, t.text) else note(soon(turn), t.stop.ifEmpty { t.title })
    }

    /** With the way to go in steps of 100 m: "turn right" alone would be too early. */
    private fun soon(turn: CarTurn) = if (turn.metres < 50) turn.text else "${ceil(turn.metres / 100).toInt() * 100} m · ${turn.text}"

    private fun note(title: String, text: String) {
        if (noted == title to text || !notifications.areNotificationsEnabled()) return
        notifications.createNotificationChannel(
            NotificationChannelCompat.Builder(CHANNEL, NotificationManagerCompat.IMPORTANCE_LOW)
                .setName(trip?.label("channel")?.ifEmpty { null } ?: "Android Auto").build(),
        )
        val open = CarPendingIntent.getCarApp(car, 1, Intent(Intent.ACTION_VIEW).setComponent(ComponentName(car, CrewCarAppService::class.java)), PendingIntent.FLAG_UPDATE_CURRENT)
        val n = NotificationCompat.Builder(car, CHANNEL)
            .setSmallIcon(R.drawable.ic_tracker_notification)
            .setContentTitle(title).setContentText(text)
            .setOnlyAlertOnce(true).setOngoing(true)
            .setCategory(NotificationCompat.CATEGORY_NAVIGATION)
            .extend(CarAppExtender.Builder().setContentTitle(title).setContentText(text).setContentIntent(open).setImportance(NotificationManagerCompat.IMPORTANCE_LOW).build())
            .build()
        try {
            notifications.notify(ID, n)
            noted = title to text
        } catch (e: SecurityException) {
            Log.w("CrewCar", "no notification", e)
        }
    }

    private fun forgetNote() {
        noted = null
        notifications.cancel(ID)
    }

    companion object {
        private const val CHANNEL = "car_trip"
        private const val ID = 0x7AC2
        private const val NEAR = 300.0

        /** The notification of a Crew that was killed. */
        fun clearOld(context: Context) = NotificationManagerCompat.from(context).cancel(ID)
    }
}
