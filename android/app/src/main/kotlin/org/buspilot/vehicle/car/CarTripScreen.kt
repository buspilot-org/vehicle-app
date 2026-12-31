package org.buspilot.vehicle.car

import androidx.car.app.CarContext
import androidx.car.app.Screen
import androidx.car.app.model.Action
import androidx.car.app.model.ActionStrip
import androidx.car.app.model.CarIcon
import androidx.car.app.model.LongMessageTemplate
import androidx.car.app.model.ParkedOnlyOnClickListener
import androidx.car.app.model.Template
import androidx.car.app.navigation.model.MessageInfo
import androidx.car.app.navigation.model.NavigationTemplate
import androidx.car.app.navigation.model.RoutingInfo
import androidx.core.graphics.drawable.IconCompat
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import org.buspilot.vehicle.R

/** The one screen: the map, the next stop and its departure time. No countdown. */
class CarTripScreen(carContext: CarContext) : Screen(carContext), DefaultLifecycleObserver {
    private val map = CarMap(carContext, lifecycle)
    private val guide = CarGuide(carContext) { invalidate() }

    /** What the template says, to send a new one only when it changes. */
    private var said: List<Any?>? = null

    private val onChange = ::changed

    init {
        lifecycle.addObserver(this)
        CarTripFeed.onChange = onChange
        changed()
    }

    private fun changed() {
        val t = CarTripFeed.now
        map.show(t)
        guide.show(t)
        val say = t?.run { listOf(title, text, (turns.firstOrNull()?.metres ?: metres)?.let(::carDistance)?.let { it.displayDistance to it.displayUnit }, turns.map { it.kind }, stop, guiding) }
        if (say == said && t != null) return
        said = say
        invalidate()
    }

    fun darkChanged() = map.darkChanged()

    override fun onDestroy(owner: LifecycleOwner) {
        if (CarTripFeed.onChange === onChange) CarTripFeed.onChange = null
        guide.close()
    }

    override fun onGetTemplate(): Template {
        val t = CarTripFeed.now
        val b = NavigationTemplate.Builder()
        val metres = t?.metres
        val paused = guide.paused && t?.guiding == true
        when {
            t == null -> b.setNavigationInfo(RoutingInfo.Builder().setLoading(true).build())
            paused -> b.setNavigationInfo(message(t.label("paused"), t.stop.ifEmpty { t.title }))
            metres != null -> b.setNavigationInfo(routing(t, metres))
            else -> b.setNavigationInfo(message(t.title, t.text))
        }
        val strip = ActionStrip.Builder()
        if (t != null && paused) {
            strip.addAction(Action.Builder().setTitle(t.label("goOn")).setOnClickListener { guide.goOn() }.build())
        }
        strip.addAction(
            Action.Builder().setIcon(icon(R.drawable.car_info))
                .setOnClickListener(ParkedOnlyOnClickListener.create { screenManager.push(MapCredits(carContext, CarTripFeed.now?.label("aboutMap").orEmpty(), map.credits)) })
                .build(),
        )
        return b.setActionStrip(strip.build())
            .setMapActionStrip(
                ActionStrip.Builder()
                    .addAction(Action.PAN)
                    .addAction(Action.Builder().setIcon(icon(R.drawable.car_plus)).setOnClickListener { map.zoomBy(1) }.build())
                    .addAction(Action.Builder().setIcon(icon(R.drawable.car_minus)).setOnClickListener { map.zoomBy(-1) }.build())
                    .addAction(Action.Builder().setIcon(icon(R.drawable.car_center)).setOnClickListener(map::recenter).build())
                    .build(),
            )
            .build()
    }

    /** The next turn or the stop, whichever comes first, and what follows it at once. */
    private fun routing(t: CarTrip, metres: Double): RoutingInfo {
        val (first, then) = guide.steps(t, metres).let { it.first() to it.getOrNull(1) }
        val b = RoutingInfo.Builder().setCurrentStep(first.first, carDistance(first.second))
        if (then != null && then.second - first.second < AT_ONCE) b.setNextStep(then.first)
        return b.build()
    }

    private fun message(title: String, text: String) =
        MessageInfo.Builder(title.ifEmpty { "Buspilot" }).apply { if (text.isNotEmpty()) setText(text) }.build()

    private fun icon(id: Int) = CarIcon.Builder(IconCompat.createWithResource(carContext, id)).build()

    private companion object {
        const val AT_ONCE = 150.0
    }
}

/** Whose map it is: the car's map has no room for it. */
private class MapCredits(carContext: CarContext, private val title: String, private val credits: String) : Screen(carContext) {
    override fun onGetTemplate(): Template =
        LongMessageTemplate.Builder("$credits\nMapLibre")
            .setTitle(title.ifEmpty { "Buspilot" }).setHeaderAction(Action.BACK).build()
}
