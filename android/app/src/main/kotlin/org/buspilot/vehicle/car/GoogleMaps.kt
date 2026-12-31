package org.buspilot.vehicle.car

import android.app.Activity
import android.app.ActivityOptions
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.view.Display
import android.widget.Toast
import org.buspilot.vehicle.R
import org.buspilot.vehicle.device.KioskController

/** Google Maps on the phone, for the ways Crew does not know (vehicle-app#257). */
object GoogleMaps {
    /** Not on a phone that is held in Crew. */
    fun allowed(context: Context) = KioskController.lockTaskState(context) == "none"

    /**
     * Starts it on the phone, with [to] ("lat,lon", a name, an address) or,
     * without it, just its map; the car shows its guidance after a tap on its
     * icon there. Never through the car (startCarApp): Android Auto sends that
     * to the navigation app used last, which is Crew itself.
     */
    fun open(context: Context, to: String?): Boolean {
        val app = context.applicationContext
        val open = Intent(app, GoogleMapsActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (to != null) open.data = Uri.parse("google.navigation:q=" + Uri.encode(to, ","))
        return allowed(app) && try {
            app.startActivity(open, ActivityOptions.makeBasic().setLaunchDisplayId(Display.DEFAULT_DISPLAY).toBundle())
            true
        } catch (e: Exception) {
            Log.w("CrewCar", "Google Maps not opened", e)
            false
        }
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
        lock.requestDismissKeyguard(
            this,
            object : KeyguardManager.KeyguardDismissCallback() {
                override fun onDismissSucceeded() = go()
                override fun onDismissCancelled() = finish()
                override fun onDismissError() = finish()
            },
        )
    }

    private fun go() {
        try {
            startActivity(Intent(Intent.ACTION_VIEW, intent.data ?: Uri.parse("geo:0,0")).setPackage("com.google.android.apps.maps").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (e: Exception) {
            // Not on this phone.
            Log.w("CrewCar", "Google Maps not opened", e)
            Toast.makeText(applicationContext, R.string.google_maps_on_phone, Toast.LENGTH_LONG).show()
        }
        finish()
    }
}
