package org.buspilot.vehicle

import android.app.Service
import android.content.Intent
import android.os.IBinder

/**
 * Debug builds only: stands in for a car screen that shows Crew, to test the
 * app without the phone's screen (README, "Without the phone's screen").
 * Started and stopped from the computer; other apps cannot.
 */
class CarStandInService : Service() {
    override fun onCreate() {
        super.onCreate()
        CrewEngine.carShows(this)
    }

    override fun onDestroy() {
        CrewEngine.carGone()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
