package org.buspilot.vehicle

import android.app.AlertDialog
import android.content.Context
import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import org.buspilot.vehicle.car.GoogleMaps
import org.buspilot.vehicle.car.NavRequest
import org.buspilot.vehicle.device.DeviceChannel
import org.buspilot.vehicle.device.KioskController

class MainActivity : FlutterActivity() {
    /** Another screen of this app took the engine over. */
    private var lostEngine = false

    override fun provideFlutterEngine(context: Context): FlutterEngine = CrewEngine.open(this)

    // The car may still need it.
    override fun shouldDestroyEngineWithHost(): Boolean = CrewEngine.endsWith(this)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        DeviceChannel.screenOpened(this)
        val again = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !again) askedForAPlace(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        askedForAPlace(intent)
    }

    /** "Navigate to X" on the phone: the same answer as in the car. */
    private fun askedForAPlace(intent: Intent?) {
        if (intent == null || !NavRequest.asksIn(intent.action, intent.dataString)) return
        val to = NavRequest.destination(intent.dataString)
        val dialog = AlertDialog.Builder(this, android.R.style.Theme_DeviceDefault_Light_Dialog_Alert)
            .setTitle(R.string.other_place_title)
            .setNegativeButton(R.string.other_place_close, null)
        if (GoogleMaps.allowed(this)) {
            dialog.setMessage(getString(R.string.other_place_text) + "\n" + getString(R.string.google_maps_for_cars))
                .setPositiveButton(R.string.google_maps) { _, _ -> GoogleMaps.open(this, to) }
        }
        dialog.show()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        CrewEngine.closed(this)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun detachFromFlutterEngine() {
        super.detachFromFlutterEngine()
        lostEngine = true
    }

    override fun onStart() {
        super.onStart()
        // Back in front without an engine it would stay empty.
        if (lostEngine) recreate()
    }

    override fun onResume() {
        super.onResume()
        KioskController.onActivityResumed(this)
    }
}
