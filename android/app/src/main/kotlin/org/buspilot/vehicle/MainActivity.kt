package org.buspilot.vehicle

import android.content.Context
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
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
