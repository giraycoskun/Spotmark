package dev.giraycoskun.spotmark.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TakeoutImporterTest {
    @Test
    fun mainSampleBatchCollapsesTwelveRowsIntoEightPlaces() {
        val input = TestFixtures.files(includeEdgeCases = false)
        assertEquals(listOf("Saved Places.json", "Starred places.csv", "Want to go.csv"), input.map { it.name }.sorted())

        val batch = TakeoutImporter.buildBatch(input)
        assertEquals(12, batch.rawRows)
        assertEquals(8, batch.places.size)
        assertEquals(4, batch.mergedInBatch)
        assertEquals(0, batch.skippedRows)
        assertTrue("Unexpected issues: ${batch.issues}", batch.issues.isEmpty())
        assertEquals(setOf("Starred places", "Want to go"), batch.categoryNames.toSet())

        val byName = batch.places.associateBy { it.name }
        assertEquals(
            setOf(
                "Jardim Botânico da Ajuda", "Miradouro da Senhora do Monte", "Time Out Market Lisboa",
                "Pastéis de Belém", "Dropped pin near Alfama", "No URL place",
                "Museu Nacional do Azulejo", "Mystery stop"
            ),
            byName.keys
        )

        val timeOut = byName.getValue("Time Out Market Lisboa")
        assertEquals(setOf("Starred places", "Want to go"), timeOut.categoryNames.toSet())
        assertEquals(setOf("food", "market", "friends"), timeOut.tags.toSet())
        assertEquals(38.70692, timeOut.coordinate!!.latitude, 0.00001)
        assertEquals(-9.14585, timeOut.coordinate!!.longitude, 0.00001)
        assertEquals("4f3b2a9c8d7e6f50", timeOut.featureKey)
        assertTrue(timeOut.note.contains("go hungry"))
        assertTrue(timeOut.note.contains("Order the pastel de nata first"))
        assertTrue(timeOut.note.contains("Shared with Sam"))
        assertTrue(timeOut.note.contains("Meet friends at the main hall"))

        val jardin = byName.getValue("Jardim Botânico da Ajuda")
        assertEquals("Lisboa", jardin.city)
        assertTrue(jardin.address.contains("Calçada da Ajuda"))
        assertEquals(38.70548, jardin.coordinate!!.latitude, 0.00001)
        assertTrue(jardin.note.contains("free entry on Sundays"))
        assertTrue(jardin.note.contains("Quiet garden for a slow morning"))
        assertTrue(jardin.note.contains("Quiet on weekdays"))
        assertEquals(setOf("Starred places"), jardin.categoryNames.toSet())

        val droppedPin = byName.getValue("Dropped pin near Alfama")
        assertEquals(setOf("Starred places", "Want to go"), droppedPin.categoryNames.toSet())
        assertEquals(38.7115, droppedPin.coordinate!!.latitude, 0.0001)
        assertEquals(-9.1290, droppedPin.coordinate!!.longitude, 0.0001)
        assertTrue(droppedPin.note.contains("Coordinates were zeroed in Takeout"))
        assertTrue(droppedPin.note.contains("Meeting point for the walking loop"))

        val museum = byName.getValue("Museu Nacional do Azulejo")
        assertEquals(38.7246, museum.coordinate!!.latitude, 0.0001)
        assertEquals(-9.1149, museum.coordinate!!.longitude, 0.0001)
        assertEquals("5f6e7d8c9b0a1b2c", museum.featureKey)
        assertEquals(listOf("Starred places"), museum.categoryNames)

        val pasteis = byName.getValue("Pastéis de Belém")
        assertEquals("Warm custard tart, cinnamon on top", pasteis.note)
        assertEquals(setOf("food", "classic"), pasteis.tags.toSet())
        assertEquals(38.6975, pasteis.coordinate!!.latitude, 0.0001)

        val mystery = byName.getValue("Mystery stop")
        assertEquals("Faro", mystery.city)
        assertEquals(37.0190, mystery.coordinate!!.latitude, 0.0001)
        assertTrue(mystery.sourceURL.isEmpty())
        assertTrue(mystery.placeId.isEmpty())
        assertEquals(PlaceSource.TAKEOUT_JSON, mystery.source)

        val noUrl = byName.getValue("No URL place")
        assertNull(noUrl.coordinate)
        assertTrue(noUrl.sourceURL.isEmpty())
        assertEquals(listOf("Want to go"), noUrl.categoryNames)
        assertEquals(PlaceSource.TAKEOUT_CSV, noUrl.source)
        assertFalse(noUrl.needsReview)
    }

    @Test
    fun localizedFiveColumnCsvParsesTurkishHeadersAndNotes() {
        val file = TestFixtures.files(includeEdgeCases = true).first { it.name == "İstanbul Trip.csv" }
        val result = TakeoutImporter.parseFile(file.name, file.data)
        assertEquals(3, result.rawRows)
        assertEquals(0, result.skippedRows)
        assertTrue(result.issues.toString(), result.issues.isEmpty())
        assertEquals(3, result.places.size)

        val byName = result.places.associateBy { it.name }
        val galata = byName.getValue("Galata Kulesi")
        assertEquals("Gün batımında git\nİlk kez 2024", galata.note)
        assertEquals(listOf("kule", "manzara"), galata.tags)
        assertEquals(listOf("İstanbul Trip"), galata.categoryNames)
        assertEquals(41.02564, galata.coordinate!!.latitude, 0.00001)
        assertEquals(28.97415, galata.coordinate!!.longitude, 0.00001)
        assertEquals("2d3c4b5a69788796", galata.featureKey)
        assertEquals(PlaceSource.TAKEOUT_CSV, galata.source)

        val suleymaniye = byName.getValue("Süleymaniye Camii")
        assertEquals(listOf("cami"), suleymaniye.tags)
        assertTrue(suleymaniye.note.isEmpty())
        assertEquals(41.0054, suleymaniye.coordinate!!.latitude, 0.0001)
        assertEquals("3f4e5d6c7b8a9990", suleymaniye.featureKey)
        assertFalse(suleymaniye.needsReview)

        val kapalicarsi = byName.getValue("Kapalıçarşı")
        assertEquals(listOf("çarşı", "hediye"), kapalicarsi.tags)
        assertEquals("4a5b6c7d8e9f0011", kapalicarsi.featureKey)
    }

    @Test
    fun ambiguousLinksAreFlaggedWithoutGuessingDetails() {
        val file = TestFixtures.files(includeEdgeCases = true).first { it.name == "Ambiguous links.csv" }
        val result = TakeoutImporter.parseFile(file.name, file.data)
        assertEquals(3, result.places.size)
        assertEquals(3, result.rawRows)
        val byName = result.places.associateBy { it.name }

        val acropolis = byName.getValue("Single place query with Place ID")
        assertEquals("ChIJN1t_tDeuEmsRUsoyG83frY4", acropolis.placeId)
        assertNull(acropolis.coordinate)
        assertEquals("Athens, Greece", acropolis.address)
        assertFalse(acropolis.needsReview)
        assertTrue(acropolis.tags.isEmpty())

        for (name in listOf("Ambiguous coffee search", "Saved list link")) {
            val entry = byName.getValue(name)
            assertNull(name, entry.coordinate)
            assertTrue(name, entry.placeId.isEmpty())
            assertTrue(name, entry.featureKey.isEmpty())
            assertTrue(name, entry.needsReview)
            assertTrue(name, entry.sourceURL.isNotEmpty())
        }
        assertEquals(2, result.issues.size)
        assertTrue(result.issues.all { it.contains("does not identify one place") })
    }

    @Test
    fun genericJsonArrayIsSupported() {
        val json = """
            [
              {"name":"Alpha Cafe","lat":41.01,"lng":28.97,"list":"Coffee","note":"Try the flat white","tags":["morning"],"placeId":"ChIJalpha123"},
              {"name":"Beta Park","latitude":48.85,"longitude":2.35,"lists":["Parks","Summer"],"url":"https://www.google.com/maps/search/48.85,2.35"}
            ]
        """.trimIndent()
        val result = TakeoutImporter.parseFile("custom.json", json.toByteArray())
        assertTrue(result.issues.toString(), result.issues.isEmpty())
        assertEquals(2, result.places.size)
        val alpha = result.places[0]
        assertEquals(listOf("Coffee"), alpha.categoryNames)
        assertEquals(listOf("morning"), alpha.tags)
        assertEquals("ChIJalpha123", alpha.placeId)
        assertEquals(41.01, alpha.latitude!!, 0.0001)
        assertEquals(PlaceSource.TAKEOUT_JSON, alpha.source)
        val beta = result.places[1]
        assertEquals(listOf("Parks", "Summer"), beta.categoryNames)
        assertTrue(beta.tags.isEmpty())
        assertEquals(48.85, beta.latitude!!, 0.0001)
        assertFalse(beta.needsReview)
    }

    @Test
    fun malformedAndEmptyFilesReturnIssuesInsteadOfCrashing() {
        val empty = TakeoutImporter.parseFile("empty.csv", ByteArray(0))
        assertEquals(0, empty.places.size)
        assertTrue(empty.issues[0].contains("empty"))

        val malformed = TakeoutImporter.parseFile("broken.json", "{not json".toByteArray())
        assertEquals(0, malformed.places.size)
        assertTrue(malformed.issues[0].contains("could not be parsed"))

        val noUrl = TakeoutImporter.parseFile("places.csv", "Title,Note\nAlpha,hello\n".toByteArray())
        assertEquals(0, noUrl.places.size)
        assertTrue(noUrl.issues[0].lowercase().contains("no url"))

        val unsupported = TakeoutImporter.parseFile("data.json", "{\"hello\":\"world\"}".toByteArray())
        assertEquals(0, unsupported.places.size)
        assertTrue(unsupported.issues[0].contains("unsupported JSON"))
    }

    @Test
    fun csvParserHandlesQuotesCommasAndNewlines() {
        val rows = CSV.parse("Title,Note,URL\r\n\"Place, with comma\",\"Line one\nLine two\",https://example.com/a\r\nLast,,https://example.com/b")
        assertEquals(3, rows.size)
        assertEquals(listOf("Place, with comma", "Line one\nLine two", "https://example.com/a"), rows[1])
        assertEquals(listOf("Last", "", "https://example.com/b"), rows[2])
    }

    @Test
    fun csvWithoutTagsColumnStoresAddressInsteadOfTreatingItAsTags() {
        val csv = "Title,Note,URL,Address\n\"A place\",\"Note\",https://www.google.com/maps/search/41.0,29.0,\"Street 1, City\"\n"
        val result = TakeoutImporter.parseFile("Address list.csv", csv.toByteArray())
        assertEquals(1, result.places.size)
        assertEquals("Street 1, City", result.places[0].address)
        assertTrue(result.places[0].tags.isEmpty())
        assertEquals(listOf("Address list"), result.places[0].categoryNames)
    }
}
