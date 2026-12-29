package dev.giraycoskun.spotmark.core

import java.math.BigInteger
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class MapsLinkParserTest {
    @Test
    fun eiffelExpansionUsesPinnedPlaceNotCamera() {
        val parsed = MapsLinkParser.parse(
            "https://www.google.com/maps/place/Tour+Eiffel/@48.8579431,2.292255,812m/data=!3m1!1e3!4m7!3m6!1s0x47e66e2964e34e2d:0x8ddca9ee380ef7e0!8m2!3d48.8583701!4d2.2944813!16zL20vMDJqODE"
        )
        assertEquals(LinkKind.PLACE, parsed.kind)
        assertEquals("Tour Eiffel", parsed.name)
        assertEquals(48.8583701, parsed.latitude ?: 0.0, 0.0000001)
        assertEquals(2.2944813, parsed.longitude ?: 0.0, 0.0000001)
        assertEquals("0x47e66e2964e34e2d:0x8ddca9ee380ef7e0", parsed.featureId)
        assertEquals("8ddca9ee380ef7e0", parsed.featureKey)
        assertNull(parsed.placeId)
    }

    @Test
    fun ftidAndAddressQueryIsSinglePlaceWithoutGuessingNameFromAddress() {
        val parsed = MapsLinkParser.parse(
            "https://www.google.com/maps?q=56+Circular+Rd,+Molly+Malone's+Irish+Pub,+Singapore+049411&ftid=0x31da190bc81cca9f:0xa85074372f62d00a&hl=en-SG"
        )
        assertEquals(LinkKind.PLACE, parsed.kind)
        assertEquals("56 Circular Rd, Molly Malone's Irish Pub, Singapore 049411", parsed.name)
        assertEquals("a85074372f62d00a", parsed.featureKey)
        assertNull(parsed.latitude)
    }

    @Test
    fun placeIdFromQueryIsKeptDistinctFromFeatureKey() {
        val parsed = MapsLinkParser.parse(
            "https://www.google.com/maps/place/Acropolis+Museum/@37.9686,23.7284,17z/data=!4m6!3m5!1s0x14a1bd2f7e5a1234:0xabcdef1234567890!8m2!3d37.9686!4d23.7284?query_place_id=ChIJN1t_tDeuEmsRUsoyG83frY4"
        )
        assertEquals(LinkKind.PLACE, parsed.kind)
        assertEquals("ChIJN1t_tDeuEmsRUsoyG83frY4", parsed.placeId)
        assertEquals("abcdef1234567890", parsed.featureKey)
    }

    @Test
    fun droppedPinUrlProducesCoordinates() {
        val parsed = MapsLinkParser.parse("https://www.google.com/maps/search/41.02564,28.97415")
        assertEquals(LinkKind.PLACE, parsed.kind)
        assertEquals("Dropped pin", parsed.name)
        assertEquals(41.02564, parsed.latitude ?: 0.0, 0.000001)
        assertEquals(28.97415, parsed.longitude ?: 0.0, 0.000001)
    }

    @Test
    fun searchWithQueryPlaceIdUsesQueryAsName() {
        val parsed = MapsLinkParser.parse("https://www.google.com/maps/search/?api=1&query=Acropolis+Museum&query_place_id=ChIJN1t_tDeuEmsRUsoyG83frY4")
        assertEquals(LinkKind.PLACE, parsed.kind)
        assertEquals("Acropolis Museum", parsed.name)
        assertEquals("ChIJN1t_tDeuEmsRUsoyG83frY4", parsed.placeId)
        assertNull(parsed.latitude)
    }

    @Test
    fun ambiguousSearchWithoutPlaceReferenceIsNotGuessed() {
        val parsed = MapsLinkParser.parse("https://www.google.com/maps/search/Coffee+in+Lisbon")
        assertEquals(LinkKind.AMBIGUOUS, parsed.kind)
        assertNull(parsed.name)
        assertNull(parsed.latitude)
        assertNull(parsed.placeId)
        assertNotNull(parsed.message)
    }

    @Test
    fun listContributionAndDirectionsLinksAreAmbiguousWithoutPlaceData() {
        val urls = listOf(
            "https://www.google.com/maps/placelists/list/JJsYTIW5umJ8dVdHm675Eg",
            "https://www.google.com/maps/contrib/102857274193873601347/place/ChIJVxO1O5msuEcRB6LE9zTfeWs/@51.194868,6.4340959",
            "https://www.google.com/maps/dir/Lisbon/Porto"
        )
        for (url in urls) {
            val parsed = MapsLinkParser.parse(url)
            assertEquals(url, LinkKind.AMBIGUOUS, parsed.kind)
            assertNull(url, parsed.name)
            assertNull(url, parsed.latitude)
            assertNull(url, parsed.placeId)
        }
    }

    @Test
    fun shortLinkWithoutResolutionIsMarkedForResolutionNotGuessed() {
        val parsed = MapsLinkParser.parse("https://maps.app.goo.gl/CdynKSHT16bufnAp9?g_st=it")
        assertEquals(LinkKind.AMBIGUOUS, parsed.kind)
        assertTrue(parsed.isShortLink)
        assertEquals("https://maps.app.goo.gl/CdynKSHT16bufnAp9", parsed.sourceURL)
        assertNull(parsed.name)
    }

    @Test
    fun nonGoogleLinksAreRejected() {
        assertEquals(LinkKind.NOT_MAPS, MapsLinkParser.parse("https://example.com/maps/place/Somewhere").kind)
        assertEquals(LinkKind.NOT_MAPS, MapsLinkParser.parse("https://evilgoogle.com/maps/place/Somewhere").kind)
        assertEquals(LinkKind.ERROR, MapsLinkParser.parse("not a link").kind)
    }

    @Test
    fun cidShortFormDerivesFeatureKeyAndNeedsName() {
        val parsed = MapsLinkParser.parse("https://maps.google.com/?cid=14925188571624524152")
        assertEquals(LinkKind.PLACE, parsed.kind)
        assertNull(parsed.name)
        assertEquals(BigInteger("14925188571624524152").toString(16), parsed.featureKey)
        assertNotNull(parsed.message)
    }

    @Test
    fun googleCountryDomainTextExtractionAndUnicodeWork() {
        val parsed = MapsLinkParser.parse(
            "Look at this: https://www.google.co.jp/maps/place/%E6%9D%B1%E4%BA%AC%E9%A7%85/@35.681236,139.767125,17z/data=!4m2!3m1!1s0x60188bfbd89f700b:0x277c49ba34ed38!8m2!3d35.681236!4d139.767125."
        )
        assertEquals(LinkKind.PLACE, parsed.kind)
        assertEquals("東京駅", parsed.name)
        assertEquals("277c49ba34ed38", parsed.featureKey)
    }

    @Test
    fun zeroCoordinatesAreRejected() {
        assertNull(PlaceCoordinate.parseLatLng("0,0"))
        assertNull(PlaceCoordinate.parseLatLng("0.0, 0.0"))
        assertNotNull(PlaceCoordinate.parseLatLng("38.7, -9.1"))
        assertFalse(PlaceCoordinate.isValid(91.0, 0.0))
    }
}
