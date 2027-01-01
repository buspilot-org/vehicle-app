package org.buspilot.vehicle.car

import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.res.Configuration
import androidx.car.app.CarAppService
import androidx.car.app.Screen
import androidx.car.app.Session
import androidx.car.app.SessionInfo
import androidx.car.app.validation.HostValidator
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import org.buspilot.vehicle.CrewEngine

/** Crew on Android Auto (vehicle-app#255). */
class CrewCarAppService : CarAppService() {
    /** Google's Android Auto and its other known hosts; in debug builds also the test tools. */
    override fun createHostValidator(): HostValidator =
        if (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0) HostValidator.ALLOW_ALL_HOSTS_VALIDATOR
        else HostValidator.Builder(this).addAllowedHosts(androidx.car.app.R.array.hosts_allowlist_sample).build()

    override fun onCreateSession(sessionInfo: SessionInfo): Session = CrewCarSession()
}

private class CrewCarSession : Session() {
    private var screen: CarTripScreen? = null

    override fun onCreateScreen(intent: Intent): Screen {
        val app = carContext.applicationContext
        CrewEngine.carShows(app)
        lifecycle.addObserver(object : DefaultLifecycleObserver {
            override fun onStart(owner: LifecycleOwner) = CrewEngine.carInFront(true)

            override fun onStop(owner: LifecycleOwner) = CrewEngine.carInFront(false)

            override fun onDestroy(owner: LifecycleOwner) = CrewEngine.carGone()
        })
        return CarTripScreen(carContext).also {
            screen = it
            opened(intent)
        }
    }

    override fun onNewIntent(intent: Intent) = opened(intent)

    private fun opened(intent: Intent) {
        when {
            NavRequest.asksIn(intent.action, intent.dataString) -> screen?.askedFor(intent.dataString)
            intent.action == CarGuide.GO_ON -> screen?.goOn()
        }
    }

    override fun onCarConfigurationChanged(newConfiguration: Configuration) {
        screen?.darkChanged()
    }
}
