package org.buspilot.cardata

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.SystemClock
import androidx.car.app.CarAppService
import androidx.car.app.CarContext
import androidx.car.app.Screen
import androidx.car.app.Session
import androidx.car.app.hardware.CarHardwareManager
import androidx.car.app.hardware.common.CarValue
import androidx.car.app.hardware.common.OnCarDataAvailableListener
import androidx.car.app.hardware.info.CarHardwareLocation
import androidx.car.app.hardware.info.CarSensors
import androidx.car.app.hardware.info.Compass
import androidx.car.app.hardware.info.Model
import androidx.car.app.hardware.info.Speed
import androidx.car.app.model.Action
import androidx.car.app.model.ActionStrip
import androidx.car.app.model.Template
import androidx.car.app.navigation.model.MessageInfo
import androidx.car.app.navigation.model.NavigationTemplate
import androidx.car.app.validation.HostValidator
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner

const val CAR_SPEED = "com.google.android.gms.permission.CAR_SPEED"

/** The car's side: listens to the car while a check runs. */
class CheckCarAppService : CarAppService() {
    /** A test app, installed by hand. */
    override fun createHostValidator(): HostValidator = HostValidator.ALLOW_ALL_HOSTS_VALIDATOR

    override fun onCreateSession(): Session = object : Session() {
        override fun onCreateScreen(intent: Intent): Screen {
            val screen = CheckScreen(carContext)
            val data = CarData(carContext)
            val onChange = {
                data.follow()
                screen.invalidate()
            }
            Check.onChange = onChange
            data.follow()
            lifecycle.addObserver(object : DefaultLifecycleObserver {
                override fun onDestroy(owner: LifecycleOwner) {
                    if (Check.onChange === onChange) Check.onChange = null
                    data.stop()
                }
            })
            return screen
        }
    }
}

/** Nothing to read or tap while driving: only whether it runs. */
private class CheckScreen(carContext: CarContext) : Screen(carContext) {
    override fun onGetTemplate(): Template {
        val info = MessageInfo.Builder(if (Check.now != null) "The check is running" else "No check is running")
            .setText(if (Check.now != null) "The results are on the phone, for later" else "While parked, tap Start on the phone")
        return NavigationTemplate.Builder().setNavigationInfo(info.build())
            .setActionStrip(ActionStrip.Builder().addAction(Action.APP_ICON).build()).build()
    }
}

/** What the car sends, into the check that runs. */
private class CarData(private val car: CarContext) {
    private var run: Run? = null
    private var stops = mutableListOf<() -> Unit>()

    /** Listens for the check that runs now, or for none. */
    fun follow() {
        if (run === Check.now) return
        stop()
        val run = Check.now ?: return
        this.run = run
        val level = car.carAppApiLevel
        run.about("Android Auto: interface $level, ${car.hostInfo?.packageName ?: "unknown app"}")
        run.carHere()
        if (level < NEEDS) return none(run, "needs interface $NEEDS of Android Auto")
        val hardware = try {
            car.getCarService(CarHardwareManager::class.java)
        } catch (e: RuntimeException) {
            return none(run, "no car data (${e.javaClass.simpleName})")
        }
        listen(run, emptyList(), null) { hardware.carInfo.fetchModel(car.mainExecutor, Once { m: Model -> model(run, m) }) }
        val c = run.comparison
        if (!allowed(CAR_SPEED)) listOf(c.speed, c.dashboard).forEach { it.missing(NOT_ALLOWED) }
        else {
            val on = OnCarDataAvailableListener<Speed> { if (this.run === run) speed(run, it) }
            listen(run, listOf(c.speed, c.dashboard), { hardware.carInfo.removeSpeedListener(on) }) { hardware.carInfo.addSpeedListener(car.mainExecutor, on) }
        }
        val sensors = hardware.carSensors
        if (!allowed(Manifest.permission.ACCESS_FINE_LOCATION)) listOf(c.position, c.direction).forEach { it.missing(NOT_ALLOWED) }
        else {
            val on = OnCarDataAvailableListener<CarHardwareLocation> { if (this.run === run) location(run, it) }
            listen(run, listOf(c.position, c.direction), { sensors.removeCarHardwareLocationListener(on) }) { sensors.addCarHardwareLocationListener(RATE, car.mainExecutor, on) }
        }
        val on = OnCarDataAvailableListener<Compass> { if (this.run === run) compass(run, it) }
        listen(run, listOf(c.compass), { sensors.removeCompassListener(on) }) { sensors.addCompassListener(RATE, car.mainExecutor, on) }
    }

    fun stop() {
        for (s in stops) {
            try {
                s()
            } catch (e: RuntimeException) {
                // The car is gone already.
            }
        }
        stops.clear()
        run?.carGone()
        run = null
    }

    private fun allowed(permission: String) = car.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun none(run: Run, why: String) {
        run.comparison.ofCar.forEach { it.missing(why) }
        run.value("car", "none", note = why)
    }

    private fun listen(run: Run, series: List<Series>, stop: (() -> Unit)?, ask: () -> Unit) {
        try {
            ask()
            if (stop != null) stops.add(stop)
        } catch (e: RuntimeException) {
            series.forEach { it.missing("refused (${e.javaClass.simpleName})") }
            run.value("car", "refused", note = e.javaClass.simpleName)
        }
    }

    private fun model(run: Run, m: Model) {
        run.about("Car: ${listOf(m.manufacturer.value, m.name.value, m.year.value).joinToString(" ") { it?.toString() ?: "?" }}")
    }

    private fun speed(run: Run, s: Speed) {
        val now = SystemClock.elapsedRealtime()
        val c = run.comparison
        // Dashboards like to show a little more: not the same value.
        fun one(what: String, v: CarValue<Float>, series: Series, came: (Long, Double) -> Unit) {
            val x = v.value
            if (x == null) series.missing(why(v)) else came(now, x.toDouble())
            run.value(what, if (x == null) why(v) else "comes", speed = x, ageMs = x?.let { age(v) })
        }
        one("car_speed", s.rawSpeedMetersPerSecond, c.speed, c::carSpeed)
        one("car_dashboard", s.displaySpeedMetersPerSecond, c.dashboard, c::carDashboard)
    }

    private fun location(run: Run, l: CarHardwareLocation) {
        val v = l.location.value
        if (v != null) {
            run.comparison.carFix(v.fix(SystemClock.elapsedRealtime()))
            return run.value("car_position", v, age(l.location))
        }
        listOf(run.comparison.position, run.comparison.direction).forEach { it.missing(why(l.location)) }
        run.value("car_position", why(l.location))
    }

    private fun compass(run: Run, c: Compass) {
        val v = c.orientations.value?.firstOrNull()
        if (v == null) run.comparison.compass.missing(why(c.orientations)) else run.comparison.carCompass(SystemClock.elapsedRealtime(), v.toDouble())
        run.value("car_compass", v?.let { "comes" } ?: why(c.orientations), bearing = v, ageMs = v?.let { age(c.orientations) })
    }

    /** Android Auto sends the time in nanoseconds, not in milliseconds as the library says. */
    private fun age(v: CarValue<*>): Long {
        val now = SystemClock.elapsedRealtime()
        val t = v.timestampMillis
        return now - if (t > now * 1000) t / 1_000_000 else t
    }

    private fun why(v: CarValue<*>) = when (v.status) {
        CarValue.STATUS_UNIMPLEMENTED -> "not offered"
        CarValue.STATUS_UNAVAILABLE -> "not available now"
        else -> "unknown"
    }

    /** The library keeps a listener only weakly in places: this one lives until it was called. */
    private class Once<T>(private val on: (T) -> Unit) : OnCarDataAvailableListener<T> {
        override fun onCarDataAvailable(data: T & Any) = on(data)
    }

    private companion object {
        const val NEEDS = 3
        const val NOT_ALLOWED = "not allowed on the phone"
        const val RATE = CarSensors.UPDATE_RATE_UI
    }
}
