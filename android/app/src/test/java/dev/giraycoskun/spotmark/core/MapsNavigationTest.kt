package dev.giraycoskun.spotmark.core

import java.net.URI
import java.net.URLDecoder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class MapsNavigationTest {
    private fun queryItems(url: String): Map<String, String> {
        val rawQuery = URI(url).rawQuery ?: return emptyMap()
        return rawQuery.split('&').associate { part ->
            val index = part.indexOf('=')
            val key = URLDecoder.decode(part.substring(0, index), "UTF-8")
            val value = URLDecoder.decode(part.substring(index + 1), "UTF-8")
            key to value
        }
    }

    @Test
    fun navigationUsesCoordinatesAndPlaceIdWhenAvailable() {
        val place = Place(
            name = "Time Out Market Lisboa", city = "Lisboa",
            latitude = 38.70692, longitude = -9.14585, placeId = "ChIJN1t_tDeuEmsRUsoyG83frY4"
        )
        val url = GoogleMapsNavigation.navigationUrl(place)!!
        val uri = URI(url)
        assertEquals("https", uri.scheme)
        assertEquals("www.google.com", uri.host)
        assertEquals("/maps/dir/", uri.path)
        val items = queryItems(url)
        assertEquals("1", items["api"])
        assertEquals("38.706920,-9.145850", items["destination"])
        assertEquals("ChIJN1t_tDeuEmsRUsoyG83frY4", items["destination_place_id"])
        assertEquals("driving", items["travelmode"])
        assertEquals("google.navigation:q=38.706920,-9.145850&mode=d", GoogleMapsNavigation.appNavigationUri(place))
    }

    @Test
    fun navigationFallsBackToNameAndCityWithoutCoordinates() {
        val place = Place(name = "Acropolis Museum", city = "Athens", placeId = "ChIJN1t_tDeuEmsRUsoyG83frY4")
        val items = queryItems(GoogleMapsNavigation.navigationUrl(place)!!)
        assertEquals("Acropolis Museum, Athens", items["destination"])
        assertEquals("ChIJN1t_tDeuEmsRUsoyG83frY4", items["destination_place_id"])
        assertNull(GoogleMapsNavigation.appNavigationUri(place))
    }

    @Test
    fun navigationDoesNotRepeatCityAlreadyInName() {
        val place = Place(name = "Lisboa Cafe", city = "Lisboa", address = "Rua 1")
        val items = queryItems(GoogleMapsNavigation.navigationUrl(place)!!)
        assertEquals("Lisboa Cafe", items["destination"])
        assertNull(items["destination_place_id"])
    }

    @Test
    fun placeUrlUsesQueryPlaceIdAndCoordinates() {
        val place = Place(name = "Somewhere", latitude = 41.02564, longitude = 28.97415, placeId = "ChIJplace")
        val url = GoogleMapsNavigation.placeUrl(place)!!
        assertEquals("/maps/search/", URI(url).path)
        val items = queryItems(url)
        assertEquals("41.025640,28.974150", items["query"])
        assertEquals("ChIJplace", items["query_place_id"])
        assertEquals("1", items["api"])
        assertEquals("geo:41.025640,28.974150?q=41.025640,28.974150(Somewhere)", GoogleMapsNavigation.appPlaceUri(place))
    }

    @Test
    fun emptyPlaceHasNoNavigationUrlAndAddressOnlyPlaceStillNavigates() {
        assertNull(GoogleMapsNavigation.navigationUrl(Place(name = "   ")))
        assertNull(GoogleMapsNavigation.placeUrl(Place(name = "   ")))
        val addressOnly = Place(name = "", address = "56 Circular Rd, Singapore")
        val items = queryItems(GoogleMapsNavigation.navigationUrl(addressOnly)!!)
        assertEquals("56 Circular Rd, Singapore", items["destination"])
    }

    @Test
    fun zeroCoordinatesAreNotUsed() {
        val trap = Place(name = "Null Island Trap", address = "Somewhere real", latitude = 0.0, longitude = 0.0, placeId = "ChIJnull")
        assertNull(trap.coordinate)
        val items = queryItems(GoogleMapsNavigation.navigationUrl(trap)!!)
        assertEquals("Null Island Trap", items["destination"])
        assertEquals("ChIJnull", items["destination_place_id"])
        assertNull(GoogleMapsNavigation.appNavigationUri(trap))
    }

    @Test
    fun appPlaceUriEncodesSpaces() {
        val place = Place(name = "Pastéis de Belém", latitude = 38.6975, longitude = -9.2032)
        val uri = GoogleMapsNavigation.appPlaceUri(place)!!
        assertTrue(uri.startsWith("geo:38.697500,-9.203200?q=38.697500,-9.203200("))
        assertTrue(uri.contains("Past%C3%A9is%20de%20Bel%C3%A9m"))
    }
}
