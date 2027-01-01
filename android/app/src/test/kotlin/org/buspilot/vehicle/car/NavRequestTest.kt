package org.buspilot.vehicle.car

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** "Navigate to X" from other apps (vehicle-app#257). */
class NavRequestTest {
    private fun to(expected: String?, uri: String?) = assertEquals("$uri", expected, NavRequest.destination(uri))

    @Test fun coordinates() {
        to("43.0605,141.3553", "geo:43.0605,141.3553")
        to("43.0605,141.3553", "geo:43.0605,141.3553?z=15")
        to("43.0605,141.3553", "GEO:43.0605,141.3553,12;u=35")
        to("-33.8568,151.2153", "geo:0,0?q=-33.8568,151.2153(Opera%20House)")
        to("1.1,2.2", "geo:1.1,2.2?mode=d&intent=navigation")
        to("1.1,2.2", "geo:1.1,2.2?q=")
    }

    @Test fun namesAndAddresses() {
        to("Googleplex", "geo:0,0?q=Googleplex")
        to("札幌駅", "geo:0,0?q=%E6%9C%AD%E5%B9%8C%E9%A7%85&mode=d&entry=assistant")
        to("札幌駅", "geo:0,0?mode=d&q=札幌駅")
        to("1600 Amphitheatre Parkway, Mountain View", "geo:0,0?q=1600+Amphitheatre+Parkway,+Mountain+View")
        to("Smith & Sons", "geo:1.1,2.2?q=Smith%20%26%20Sons")
    }

    @Test fun nothingToUse() {
        for (bad in listOf(null, "", "geo", "geo:", "geo:?", "geo:?q", "geo:0,0", "geo:0,0?q=", "geo:0,0?q=%", "geo:0,0?q=%zz", "geo:abc,def", "geo:95,10", "geo:10,181", "geo:0,0?q=999,999", "geo:NaN,NaN", "geo:1", "geo:,", "http://example.com/?q=x", "geo:0,0?q=%00%0A")) to(null, bad)
        assertEquals(200, NavRequest.destination("geo:0,0?q=" + "a".repeat(100_000))!!.length)
    }

    @Test fun tellsRequestsApart() {
        assertTrue(NavRequest.isOne("geo:abc"))
        assertTrue(NavRequest.isOne("geo.offline:1,2"))
        assertFalse(NavRequest.isOne("https://example.com"))
        assertFalse(NavRequest.isOne(null))
    }
}
