package org.buspilot.vehicle.car

import java.net.URLDecoder

/**
 * Reads "navigate to X" from another app or the voice assistant
 * (vehicle-app#257): `geo:lat,lon`, `geo:0,0?q=name or address`,
 * `geo:0,0?q=lat,lon(label)`. No Android classes, so that it is tested on the
 * computer (`gradlew :app:testDebugUnitTest`).
 */
object NavRequest {
    private val point = Regex("""^\s*([+-]?\d{1,3}(?:\.\d+)?)\s*,\s*([+-]?\d{1,3}(?:\.\d+)?)\s*(?:,[^;(]*)?(?:;.*)?(?:\(.*\))?\s*$""")
    private val numbers = Regex("""^[\s+\-.,\d]*,[\s+\-.,\d]*$""")

    fun isOne(uri: String?) = uri != null && uri.substringBefore(':', "").lowercase() in setOf("geo", "geo.offline")

    /** Whether an app or the voice assistant asks for a way somewhere. */
    fun asksIn(action: String?, uri: String?) = action == "androidx.car.app.action.NAVIGATE" || isOne(uri)

    /** "lat,lon", a name or an address for the map app; null when there is nothing to use. */
    fun destination(uri: String?): String? {
        if (uri == null || !isOne(uri)) return null
        val rest = uri.take(4_000).substringAfter(':').substringBefore('#')
        val asked = rest.substringAfter('?', "").split('&').firstOrNull { it.startsWith("q=") }?.substring(2)
        val q = asked?.let { runCatching { URLDecoder.decode(it, "UTF-8") }.getOrNull() }
            ?.filterNot(Char::isISOControl)?.trim()?.take(200)
        if (!q.isNullOrEmpty()) return if (point.matches(q)) coordinates(q) else q.takeUnless(numbers::matches)
        return coordinates(rest.substringBefore('?'))
    }

    private fun coordinates(text: String): String? {
        val (lat, lon) = point.find(text)?.destructured ?: return null
        val y = lat.toDouble()
        val x = lon.toDouble()
        // 0,0 stands for "no coordinates" in these requests.
        if (y !in -90.0..90.0 || x !in -180.0..180.0 || (y == 0.0 && x == 0.0)) return null
        return "$lat,$lon"
    }
}
