package org.buspilot.vehicle.car

import android.app.Activity
import android.app.ActivityOptions
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Display
import android.widget.Toast
import org.buspilot.vehicle.R
import org.buspilot.vehicle.device.KioskController

/** Google Maps on the phone, for the ways Crew does not know (vehicle-app#257). */
object GoogleMaps {
    /** Not on a phone that is held in Crew. */
    fun allowed(context: Context) = KioskController.lockTaskState(context) == "none"

    /** Android may keep the phone's screen from opening, without a word. */
    private const val STARTS_WITHIN = 5_000L

    /** The phone waits to be unlocked, and nobody does. */
    private const val UNLOCKED_WITHIN = 60_000L
    private const val ASKED = "asked"

    private val main = Handler(Looper.getMainLooper())
    private var asked = 0
    private var done: ((Int?) -> Unit)? = null

    /**
     * Starts it on the phone, with [to] ("lat,lon", a name, an address) or,
     * without it, just its map; the car shows its guidance after a tap on its
     * icon there. Never through the car (startCarApp): Android Auto sends that
     * to the navigation app used last, which is Crew itself.
     *
     * [then] hears whether it opened: null, or the text that says why not (yet).
     * After such a text it may still hear that it did.
     */
    fun open(context: Context, to: String?, then: (Int?) -> Unit = {}) {
        val app = context.applicationContext
        val id = ++asked
        done = then
        if (!allowed(app)) return tell(id, R.string.google_maps_not_opened)
        // A new one, also when an older one still waits for the phone to be unlocked.
        val open = Intent(app, GoogleMapsActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK).putExtra(ASKED, id)
        if (to != null) open.data = Uri.parse("google.navigation:q=" + Uri.encode(to, ","))
        val phone = if (Build.VERSION.SDK_INT >= 26) ActivityOptions.makeBasic().setLaunchDisplayId(Display.DEFAULT_DISPLAY).toBundle() else null
        sayLater(STARTS_WITHIN)
        try {
            app.startActivity(open, phone)
        } catch (e: Exception) {
            Log.w("CrewCar", "Google Maps not opened", e)
            tell(id, R.string.google_maps_not_opened)
        }
    }

    /** The phone's screen came up; unlocking it may take a while. */
    internal fun started(activity: Intent) {
        if (activity.getIntExtra(ASKED, 0) == asked) sayLater(UNLOCKED_WITHIN)
    }

    /** The phone asks to be unlocked: the driver should not do that on the move. */
    internal fun locked(activity: Intent) {
        if (activity.getIntExtra(ASKED, 0) == asked) done?.invoke(R.string.google_maps_locked)
    }

    /** Says that it is not open yet; [done] stays, for when it opens after all. */
    private fun sayLater(ms: Long) {
        main.removeCallbacksAndMessages(null)
        main.postDelayed({ done?.invoke(R.string.google_maps_not_opened) }, ms)
    }

    internal fun ended(activity: Intent, why: Int?) = tell(activity.getIntExtra(ASKED, 0), why)

    private fun tell(id: Int, why: Int?) {
        if (id != asked) return
        main.removeCallbacksAndMessages(null)
        val then = done ?: return
        done = null
        then(why)
    }
}

/**
 * Switches the phone's screen on first: in the car it is usually off, and
 * Google Maps starts guiding only once it is on. A phone locked with a PIN
 * still has to be unlocked.
 */
class GoogleMapsActivity : Activity() {
    private var opened = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        GoogleMaps.started(intent)
        if (Build.VERSION.SDK_INT >= 27) {
            setTurnScreenOn(true)
            setShowWhenLocked(true)
        }
    }

    override fun onResume() {
        super.onResume()
        if (opened) return
        opened = true
        val lock = getSystemService(KeyguardManager::class.java)
        if (Build.VERSION.SDK_INT < 26 || !lock.isKeyguardLocked) return go()
        GoogleMaps.locked(intent)
        lock.requestDismissKeyguard(
            this,
            object : KeyguardManager.KeyguardDismissCallback() {
                override fun onDismissSucceeded() = go()
                override fun onDismissCancelled() = end(R.string.google_maps_not_opened)
                override fun onDismissError() = end(R.string.google_maps_not_opened)
            },
        )
    }

    private fun go() {
        val why = try {
            startActivity(Intent(Intent.ACTION_VIEW, intent.data ?: Uri.parse("geo:0,0")).setPackage("com.google.android.apps.maps").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            null
        } catch (e: Exception) {
            Log.w("CrewCar", "Google Maps not opened", e)
            Toast.makeText(applicationContext, R.string.google_maps_missing, Toast.LENGTH_LONG).show()
            R.string.google_maps_missing
        }
        end(why)
    }

    private fun end(why: Int?) {
        GoogleMaps.ended(intent, why)
        finish()
    }

    override fun onDestroy() {
        // Closed before it was unlocked.
        if (isFinishing) GoogleMaps.ended(intent, R.string.google_maps_not_opened)
        super.onDestroy()
    }
}
