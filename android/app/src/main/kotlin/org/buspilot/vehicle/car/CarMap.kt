package org.buspilot.vehicle.car

import android.animation.ValueAnimator
import android.app.Presentation
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Rect
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.view.Surface
import android.view.animation.LinearInterpolator
import androidx.car.app.AppManager
import androidx.car.app.CarContext
import androidx.car.app.SurfaceCallback
import androidx.car.app.SurfaceContainer
import androidx.core.text.HtmlCompat
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import org.maplibre.android.MapLibre
import org.maplibre.android.camera.CameraPosition
import org.maplibre.android.camera.CameraUpdateFactory
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.geometry.LatLngBounds
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.MapLibreMapOptions
import org.maplibre.android.maps.MapView
import org.maplibre.android.maps.Style
import org.maplibre.android.style.expressions.Expression.eq
import org.maplibre.android.style.expressions.Expression.get
import org.maplibre.android.style.expressions.Expression.has
import org.maplibre.android.style.expressions.Expression.literal
import org.maplibre.android.style.expressions.Expression.match
import org.maplibre.android.style.expressions.Expression.neq
import org.maplibre.android.style.expressions.Expression.stop
import org.maplibre.android.style.layers.CircleLayer
import org.maplibre.android.style.layers.LineLayer
import org.maplibre.android.style.layers.Property
import org.maplibre.android.style.layers.PropertyFactory.circleColor
import org.maplibre.android.style.layers.PropertyFactory.circleRadius
import org.maplibre.android.style.layers.PropertyFactory.circleStrokeColor
import org.maplibre.android.style.layers.PropertyFactory.circleStrokeWidth
import org.maplibre.android.style.layers.PropertyFactory.iconAllowOverlap
import org.maplibre.android.style.layers.PropertyFactory.iconIgnorePlacement
import org.maplibre.android.style.layers.PropertyFactory.iconImage
import org.maplibre.android.style.layers.PropertyFactory.iconRotate
import org.maplibre.android.style.layers.PropertyFactory.iconRotationAlignment
import org.maplibre.android.style.layers.PropertyFactory.lineCap
import org.maplibre.android.style.layers.PropertyFactory.lineColor
import org.maplibre.android.style.layers.PropertyFactory.lineDasharray
import org.maplibre.android.style.layers.PropertyFactory.lineJoin
import org.maplibre.android.style.layers.PropertyFactory.lineWidth
import org.maplibre.android.style.layers.SymbolLayer
import org.maplibre.android.style.sources.GeoJsonSource
import org.maplibre.geojson.Feature
import org.maplibre.geojson.Point

/**
 * The map on the car's screen, drawn by the same MapLibre library as the
 * phone's map: the car gives a surface, a virtual display draws onto it, and
 * an ordinary map view lives on that display.
 *
 * Everything here runs on the main thread. The map must never take the rest
 * of the car's screen down with it.
 */
class CarMap(private val car: CarContext, lifecycle: Lifecycle) : SurfaceCallback, DefaultLifecycleObserver {
    private val main = Handler(Looper.getMainLooper())

    private var surface: Surface? = null
    private var display: VirtualDisplay? = null
    private var window: Presentation? = null
    private var view: MapView? = null
    private var map: MapLibreMap? = null
    private var style: Style? = null

    private var width = 0
    private var height = 0
    private var dpi = 160
    private var free: Rect? = null

    /** Crew is the small tile beside another app: the car shows no messages there. */
    val narrow get() = free?.let { it.width() < width * 0.45 } ?: false

    private var trip: CarTrip? = null
    private var drawnLine: String? = null
    private var drawnStops: String? = null

    /** The trip and place the camera was moved for. */
    private var framed: String? = null
    private var at: LatLng? = null
    private var towards: Double? = null

    /** Where the bus is drawn now, on its way to [at], and the way it points. */
    private var shown: LatLng? = null
    private var facing: Double? = null
    private var glide: ValueAnimator? = null
    private var follows = true

    /** The driver moved the map away from the bus. */
    private var away = false

    /** How far below the middle the bus sits now, on its way to what [mode] says. */
    private var low = 0.2
    private var zoom = FOLLOW_ZOOM

    /** The zoom the camera's way began with. */
    private var zoomBefore = FOLLOW_ZOOM
    private var mode: CarView? = null

    /** The style that is shown or on its way; "" for the plain one. */
    private var wanted: String? = null
    private val giveUp = Runnable { plain() }
    private var failures = 0
    private val tryAgain = Runnable { load() }

    /** Whose map it is, as its sources say; they are known only once they loaded. */
    val credits: String
        get() {
            var said = ""
            safely("credits") {
                said = style?.sources.orEmpty().mapNotNull { it.attribution }
                    .map { HtmlCompat.fromHtml(it, HtmlCompat.FROM_HTML_MODE_LEGACY).toString().trim() }
                    .filter { it.isNotEmpty() }.distinct().joinToString("\n")
            }
            // Not all sources may have loaded; this one is always due.
            return if ("OpenStreetMap" in said) said else "$said\n© OpenStreetMap contributors\n© OpenMapTiles".trim()
        }

    init {
        lifecycle.addObserver(this)
        car.getCarService(AppManager::class.java).setSurfaceCallback(this)
    }

    fun show(t: CarTrip?) {
        val otherTrip = t?.trip != trip?.trip
        val styles = t?.styleLight != trip?.styleLight || t?.styleDark != trip?.styleDark
        trip = t
        if (otherTrip) {
            framed = null
            at = null
            shown = null
            towards = null
            facing = null
            follows = true
        }
        val other = t?.view?.takeIf { it.name != mode?.name }
        if (other != null) {
            mode = other
            zoom = other.zoom
        }
        safely("show") {
            if (styles || wanted == null) load()
            draw()
            if (other != null) recenter()
        }
    }

    fun darkChanged() = safely("style") { load() }

    fun zoomBy(steps: Int) = safely("zoom") {
        zoom = (zoom + steps).coerceIn(10.0, 18.0)
        val m = map ?: return@safely
        val place = at
        if (follows && place != null) glideTo(place, towards) else m.animateCamera(CameraUpdateFactory.zoomBy(steps.toDouble()), 300)
    }

    fun recenter() = safely("camera") {
        follows = true
        framed = null
        val place = at
        if (place != null) glideTo(place, towards) else frame()
    }

    // The car's surface.

    override fun onSurfaceAvailable(container: SurfaceContainer) {
        val s = container.surface ?: return
        if (!s.isValid || container.width <= 0 || container.height <= 0) return
        val same = s === surface && container.width == width && container.height == height && container.dpi == dpi
        if (same && view != null) return
        close()
        surface = s
        width = container.width
        height = container.height
        dpi = container.dpi
        safely("open") { open(s) }
    }

    override fun onSurfaceDestroyed(container: SurfaceContainer) = close()

    override fun onStableAreaChanged(area: Rect) {
        if (area.isEmpty) return
        free = Rect(area)
        safely("padding") {
            framed = null
            at?.takeIf { follows }?.let(::jumpTo) ?: frame()
        }
    }

    override fun onScroll(distanceX: Float, distanceY: Float) = safely("scroll") {
        follows = false
        away = true
        map?.scrollBy(-distanceX, -distanceY)
    }

    override fun onScale(focusX: Float, focusY: Float, scaleFactor: Float) = safely("scale") {
        val by = Math.log(scaleFactor.toDouble()) / Math.log(2.0)
        zoom = (zoom + by).coerceIn(10.0, 18.0)
        zoomBefore += by // else the next step of a glide would take it back
        map?.moveCamera(CameraUpdateFactory.zoomBy(by))
    }

    private fun open(s: Surface) {
        MapLibre.getInstance(car.applicationContext)
        val d = car.getSystemService(DisplayManager::class.java).createVirtualDisplay(
            "Crew car map", width, height, dpi, s,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_PRESENTATION or DisplayManager.VIRTUAL_DISPLAY_FLAG_OWN_CONTENT_ONLY,
        )
        display = d
        val w = Presentation(car, d.display)
        window = w
        val options = MapLibreMapOptions.createFromAttributes(w.context)
            .compassEnabled(false).logoEnabled(false).attributionEnabled(false)
            // A SurfaceView has no window to sit behind on this display.
            .textureMode(true)
            .camera(CameraPosition.Builder().target(LatLng(36.5, 137.5)).zoom(4.5).build()) // Japan, until a place is known
        val v = MapView(w.context, options)
        view = v
        v.onCreate(null)
        v.addOnDidFailLoadingMapListener { reason ->
            Log.w(TAG, "map style not loaded: $reason")
            main.post { if (view === v && style == null) plain() }
        }
        w.setContentView(v)
        w.show()
        v.onStart()
        v.onResume()
        v.getMapAsync { m ->
            if (view !== v) return@getMapAsync
            map = m
            safely("start") {
                pad()
                load()
            }
        }
    }

    private fun close() {
        main.removeCallbacks(giveUp)
        main.removeCallbacks(tryAgain)
        val v = view
        view = null
        map = null
        forget()
        wanted = null
        safely("close") {
            v?.onPause()
            v?.onStop()
            v?.onDestroy()
        }
        safely("close") { window?.dismiss() }
        window = null
        safely("close") { display?.release() }
        display = null
        surface?.release()
        surface = null
    }

    override fun onDestroy(owner: LifecycleOwner) = close()

    // The style.

    /** Loads the map for the light or dark theme; the plain one if it takes too long. */
    private fun load() {
        main.removeCallbacks(tryAgain)
        val m = map ?: return
        val t = trip ?: return
        val url = if (car.isDarkMode) t.styleDark else t.styleLight
        if (url.isEmpty() || url == wanted && style != null) return
        wanted = url
        forget()
        main.removeCallbacks(giveUp)
        main.postDelayed(giveUp, PATIENCE_MS)
        m.setStyle(Style.Builder().fromUri(url)) { loaded(it, url) }
    }

    /** Without signal MapLibre draws nothing at all, not even our own line: one colour instead. */
    private fun plain() {
        val m = map ?: return
        main.removeCallbacks(giveUp)
        wanted = ""
        forget()
        val ground = if (car.isDarkMode) "#1b2226" else "#f2f1ec"
        m.setStyle(Style.Builder().fromJson("""{"version":8,"sources":{},"layers":[{"id":"ground","type":"background","paint":{"background-color":"$ground"}}]}""")) { loaded(it, "") }
        // Each try stops the bus on the map until a style is there: less and less often.
        main.postDelayed(tryAgain, RETRY_MS shl failures.coerceAtMost(3))
        failures++
    }

    private fun loaded(s: Style, url: String) {
        if (url != wanted) return
        main.removeCallbacks(giveUp)
        if (url.isNotEmpty()) failures = 0
        safely("layers") {
            addLayers(s)
            style = s
            shown = null // a button may have moved it meanwhile, with nothing to draw it on
            draw()
        }
    }

    private fun forget() {
        glide?.cancel()
        shown = null
        style = null
        drawnLine = null
        drawnStops = null
        framed = null
    }

    /** As the phone's map draws them (lib/src/map/maplibre_road_map.dart), larger, in the colours of the light or dark theme. */
    private fun addLayers(s: Style) {
        val primary = if (car.isDarkMode) PRIMARY_DARK else PRIMARY
        val passed = if (car.isDarkMode) PASSED_DARK else PASSED
        for (id in listOf(LINE, STOPS, BUS)) s.addSource(GeoJsonSource(id, EMPTY))
        val round = arrayOf(lineCap(Property.LINE_CAP_ROUND), lineJoin(Property.LINE_JOIN_ROUND))
        s.addLayer(LineLayer("crew-line-edge", LINE).withProperties(lineColor(EDGE), lineWidth(12f), *round))
        s.addLayer(LineLayer("crew-line", LINE).withProperties(lineColor(primary), lineWidth(8f), *round).withFilter(neq(get("straight"), literal(true))))
        s.addLayer(LineLayer("crew-line-straight", LINE).withProperties(lineColor(primary), lineWidth(8f), lineDasharray(arrayOf(1.5f, 1.5f))).withFilter(eq(get("straight"), literal(true))))
        s.addLayer(
            CircleLayer("crew-stops", STOPS).withProperties(
                circleRadius(match(get("kind"), literal(8f), stop("next", 13f), stop("passed", 6f))),
                circleColor(match(get("kind"), literal(EDGE), stop("next", ACCENT), stop("passed", passed))),
                circleStrokeColor(match(get("kind"), literal(primary), stop("passed", EDGE))),
                circleStrokeWidth(3f),
            ),
        )
        s.addImage(ARROW, arrow())
        s.addLayer(CircleLayer("crew-bus", BUS).withProperties(circleRadius(14f), circleColor(primary), circleStrokeColor(EDGE), circleStrokeWidth(4f)))
        s.addLayer(
            SymbolLayer("crew-bus-arrow", BUS).withProperties(
                iconImage(ARROW), iconRotate(get("heading")), iconRotationAlignment(Property.ICON_ROTATION_ALIGNMENT_MAP),
                iconAllowOverlap(true), iconIgnorePlacement(true),
            ).withFilter(has("heading")),
        )
    }

    /** Which way the bus goes, as the phone's map has it on large screens. */
    private fun arrow(): Bitmap {
        val px = 18 * dpi / 160f
        val picture = Bitmap.createBitmap(px.toInt(), px.toInt(), Bitmap.Config.ARGB_8888)
        picture.density = dpi
        val shape = Path().apply {
            moveTo(px * .5f, px * .08f)
            lineTo(px * .84f, px * .86f)
            lineTo(px * .5f, px * .68f)
            lineTo(px * .16f, px * .86f)
            close()
        }
        Canvas(picture).drawPath(shape, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor(EDGE) })
        return picture
    }

    // The trip.

    private fun draw() {
        val s = style ?: return
        val t = trip
        val line = t?.line ?: EMPTY
        if (line != drawnLine) {
            s.getSourceAs<GeoJsonSource>(LINE)?.setGeoJson(line)
            drawnLine = line
        }
        val stops = t?.stops ?: EMPTY
        if (stops != drawnStops) {
            s.getSourceAs<GeoJsonSource>(STOPS)?.setGeoJson(stops)
            drawnStops = stops
        }
        val lat = t?.lat
        val lon = t?.lon
        if (lat == null || lon == null) {
            glide?.cancel()
            at = null
            shown = null
            facing = null
            s.getSourceAs<GeoJsonSource>(BUS)?.setGeoJson(EMPTY)
            if (follows) frame()
            return
        }
        val place = LatLng(lat, lon)
        val heading = t.heading
        if (place == at && heading == towards && shown != null) return
        at = place
        towards = heading
        framed = null
        glideTo(place, heading)
    }

    /**
     * Bus and camera move together: else the bus would hop ahead with every
     * position. The camera comes from wherever it is, so that another view,
     * zoom or direction does not jump either.
     */
    private fun glideTo(to: LatLng, heading: Double?) {
        glide?.cancel()
        val from = shown
        val camera = map?.cameraPosition
        if (from == null || camera == null || from.distanceTo(to) > FAR_METRES) {
            putBus(to, heading ?: facing)
            if (follows) jumpTo(to)
            return
        }
        val pointed = facing ?: heading
        val turn = if (heading == null || pointed == null) 0.0 else turnBetween(pointed, heading)
        val start = camera.target?.takeIf { away } ?: from
        val spin = turnBetween(camera.bearing, bearing(heading ?: pointed, camera.bearing))
        val lowBefore = low
        zoomBefore = camera.zoom
        glide = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = if (from == to) STANDING_MS else STEP_MS
            interpolator = LinearInterpolator()
            var last = 0L
            addUpdateListener {
                val t = it.animatedFraction.toDouble()
                val now = SystemClock.uptimeMillis()
                if (t < 1 && now - last < FRAME_MS) return@addUpdateListener
                last = now
                safely("glide") {
                    putBus(between(from, to, t), pointed?.plus(turn * t))
                    if (follows) {
                        low = between(lowBefore, mode?.ahead ?: low, t)
                        look(between(start, to, t), between(zoomBefore, zoom, t), camera.bearing + spin * t, between(camera.tilt, mode?.pitch ?: 0.0, t))
                        if (t >= 1) away = false
                    }
                }
            }
            start()
        }
    }

    private fun putBus(place: LatLng, heading: Double?) {
        shown = place
        facing = heading
        val bus = Feature.fromGeometry(Point.fromLngLat(place.longitude, place.latitude))
        heading?.let { bus.addNumberProperty("heading", it) }
        style?.getSourceAs<GeoJsonSource>(BUS)?.setGeoJson(bus)
    }

    private fun jumpTo(place: LatLng) {
        away = false
        low = mode?.ahead ?: low
        look(place, zoom, bearing(facing, map?.cameraPosition?.bearing ?: 0.0), mode?.pitch ?: 0.0)
    }

    private fun bearing(heading: Double?, now: Double) = if (mode?.turns == false) 0.0 else heading ?: now

    private fun look(place: LatLng, zoom: Double, bearing: Double, tilt: Double) {
        val m = map ?: return
        pad()
        m.moveCamera(CameraUpdateFactory.newCameraPosition(CameraPosition.Builder().target(place).zoom(zoom).bearing(bearing).tilt(tilt).build()))
    }

    /** Without a bus: the whole trip, once. */
    private fun frame() {
        val m = map ?: return
        val b = trip?.bounds ?: return
        val key = b.joinToString()
        if (key == framed) return
        val edge = height / 10
        val bounds = LatLngBounds.from(maxOf(b[2], b[0] + 0.002), maxOf(b[3], b[1] + 0.002), b[0], b[1])
        val f = free ?: Rect(0, 0, width, height)
        m.setPadding(0, 0, 0, 0)
        m.moveCamera(CameraUpdateFactory.newLatLngBounds(bounds, 0.0, 0.0, f.left + edge, f.top + edge, width - f.right + edge, height - f.bottom + edge))
        framed = key
    }

    /** Keeps the bus clear of what the car draws over the map, and low: what comes next has the room. */
    private fun pad() {
        val m = map ?: return
        val f = free ?: Rect(0, 0, width, height)
        m.setPadding(f.left, f.top + (f.height() * 2 * low).toInt(), width - f.right, height - f.bottom)
    }

    private inline fun safely(what: String, run: () -> Unit) {
        try {
            run()
        } catch (e: RuntimeException) {
            Log.w(TAG, "map: $what failed", e)
        } catch (e: LinkageError) {
            Log.w(TAG, "map: $what failed", e) // its native library did not load
        }
    }

    private companion object {
        const val TAG = "CrewCar"
        const val FOLLOW_ZOOM = 15.5
        const val PATIENCE_MS = 8_000L
        const val STEP_MS = 1_000L
        const val STANDING_MS = 300L
        const val FRAME_MS = 60L

        /** Further than this the bus does not glide: it was not seen in between. */
        const val FAR_METRES = 300.0
        const val RETRY_MS = 60_000L
        const val LINE = "crew-line"
        const val STOPS = "crew-stops"
        const val BUS = "crew-bus"
        const val ARROW = "crew-arrow"
        const val EDGE = "#ffffff"

        // As in lib/src/ui/brand/buspilot_tokens.dart: primary, accent and unknown.
        const val PRIMARY = "#00777f"
        const val PRIMARY_DARK = "#3fb6bd"
        const val ACCENT = "#f8b500"
        const val PASSED = "#6b7480"
        const val PASSED_DARK = "#8a96a3"
        const val EMPTY = """{"type":"FeatureCollection","features":[]}"""
    }
}

/** The shorter way from one direction to another, in degrees: right is positive. */
internal fun turnBetween(from: Double, to: Double) = ((to - from) % 360 + 540) % 360 - 180

private fun between(a: Double, b: Double, t: Double) = a + (b - a) * t
private fun between(a: LatLng, b: LatLng, t: Double) = LatLng(between(a.latitude, b.latitude, t), between(a.longitude, b.longitude, t))
