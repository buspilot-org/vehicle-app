package org.buspilot.cardata

import android.content.Context
import android.os.Build
import android.os.SystemClock
import java.io.File
import java.io.IOException
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** The check that runs, if any. Everything here is on the main thread. */
object Check {
    var now: Run? = null
        private set

    /** Told when a check starts or ends, for the car's side. */
    var onChange: (() -> Unit)? = null

    fun start(context: Context) {
        if (now != null) return
        now = Run(folder(context))
        onChange?.invoke()
    }

    fun end() {
        val ended = now ?: return
        now = null
        // The car's side still has to say that it stops.
        onChange?.invoke()
        ended.close()
    }

    fun folder(context: Context) = File(context.filesDir, "checks").apply { mkdirs() }
}

/** One check: every value as it comes into a file with places, and a summary without any. */
class Run(folder: File) {
    private val name = SimpleDateFormat("yyyy-MM-dd-HHmmss", Locale.ROOT).format(Date())
    private val start = SystemClock.elapsedRealtime()
    private val summaryFile = File(folder, "$name-summary.txt")
    private val out = File(folder, "$name-values.csv").bufferedWriter()
    private var kept = 0L

    val comparison = Comparison()

    /** What the car says about itself and the connection, once each. */
    private val about = linkedSetOf("Phone: ${Build.MANUFACTURER} ${Build.MODEL}, Android ${Build.VERSION.RELEASE}")

    /** Whether the values get to the file. */
    var writes = true
        private set

    init {
        write("seconds,what,state,lat,lon,accuracy_m,speed_ms,bearing_deg,age_ms,note\n")
        keep()
    }

    fun about(line: String) {
        if (about.add(line)) keep()
    }

    /** One line of the file; [ageMs]: how old the value was when it came. */
    fun value(what: String, state: String, lat: Double? = null, lon: Double? = null, accuracy: Float? = null, speed: Float? = null, bearing: Float? = null, ageMs: Long? = null, note: String = "") {
        val at = (SystemClock.elapsedRealtime() - start) / 1000.0
        write(listOf(String.format(Locale.ROOT, "%.3f", at), what, state, lat, lon, accuracy, speed, bearing, ageMs, note).joinToString(",") { it?.toString().orEmpty() } + "\n")
        // Not lost when the phone runs out of power on the way.
        if (SystemClock.elapsedRealtime() - kept > KEEP_MS) keep()
    }

    val summary: String
        get() {
            val now = SystemClock.elapsedRealtime()
            val car = withCar + (carSince?.let { now - it } ?: 0)
            return (listOf("Car data check, ${minutes(now - start)}, with the car ${minutes(car)}") + about + "" + comparison.lines(now)).joinToString("\n")
        }

    private fun minutes(ms: Long) = String.format(Locale.ROOT, "%.1f min", ms / 60000.0)

    private var carSince: Long? = null
    private var withCar = 0L

    fun carHere() {
        carSince = SystemClock.elapsedRealtime()
        value("car", "connected")
    }

    fun carGone() {
        val now = SystemClock.elapsedRealtime()
        comparison.carGone(now)
        withCar += now - (carSince ?: now)
        carSince = null
        value("car", "gone")
    }

    private fun write(line: String) = quietly { out.write(line) }

    private fun keep() {
        kept = SystemClock.elapsedRealtime()
        quietly {
            out.flush()
            summaryFile.writeText(summary + "\n")
        }
    }

    fun close() {
        keep()
        quietly { out.close() }
    }

    /** A full phone must not stop the check. */
    private fun quietly(run: () -> Unit) {
        try {
            run()
        } catch (e: IOException) {
            writes = false
        }
    }

    private companion object {
        const val KEEP_MS = 5000L
    }
}
