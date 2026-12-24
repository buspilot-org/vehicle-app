package org.buspilot.vehicle

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import org.buspilot.vehicle.device.ConnectionBack
import org.buspilot.vehicle.device.DeviceChannel
import org.buspilot.vehicle.device.KioskController

class MainActivity : FlutterActivity() {
    private var connectionBack: ConnectionBack? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        DeviceChannel.register(flutterEngine, this)
        connectionBack = ConnectionBack.register(flutterEngine, this)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        connectionBack?.stop()
        connectionBack = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onResume() {
        super.onResume()
        KioskController.onActivityResumed(this)
    }
}
