package dev.giraycoskun.spotmark.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class FuzzySearchTest {
    private val categories = listOf(
        Category("c1", "Food & drink", "#C28A1A", 0),
        Category("c2", "Outdoors", "#5E8C4A", 0)
    )

    private fun place(
        name: String,
        city: String = "",
        address: String = "",
        tags: List<String> = emptyList(),
        categoryIds: List<String> = emptyList(),
        note: String = "",
        importedNote: String = ""
    ) = Place(
        name = name, city = city, address = address, tags = tags,
        categoryIds = categoryIds, note = note, importedNote = importedNote
    )

    @Test
    fun accentAndTurkishFoldingMatchesAcrossFields() {
        val belem = place("Pastéis de Belém", city = "Lisboa", tags = listOf("classic"))
        val istanbul = place("İstanbul Kafeleri", city = "İstanbul")
        val galata = place("Galata Kulesi", city = "İstanbul", tags = listOf("manzara"))
        val all = listOf(belem, istanbul, galata)

        assertEquals(listOf("Pastéis de Belém"), FuzzySearch.rank(all, categories, "pasteis").map { it.name })
        assertEquals(listOf("Pastéis de Belém"), FuzzySearch.rank(all, categories, "belem").map { it.name })
        assertEquals(listOf("Galata Kulesi", "İstanbul Kafeleri"), FuzzySearch.rank(all, categories, "istanbul").map { it.name }.sorted())
        assertTrue(FuzzySearch.rank(all, categories, "kapalicarsi").isEmpty())
    }

    @Test
    fun typoSearchFindsRestaurantCoffeeAndMuseum() {
        val restaurant = place("Cantina Restaurant", city = "Lisbon")
        val coffee = place("Morning Coffee Lab", city = "Lisbon")
        val museum = place("City Museum", city = "Lisbon")
        val all = listOf(restaurant, coffee, museum)

        assertEquals(listOf("Cantina Restaurant"), FuzzySearch.rank(all, categories, "resturant").map { it.name })
        assertEquals(listOf("Morning Coffee Lab"), FuzzySearch.rank(all, categories, "cofee").map { it.name })
        assertEquals(listOf("City Museum"), FuzzySearch.rank(all, categories, "museam").map { it.name })
    }

    @Test
    fun subsequenceFindsAbbreviatedWords() {
        val starbucks = place("Starbucks Reserve", city = "Istanbul")
        val other = place("Blue Bottle", city = "Tokyo")
        assertEquals(listOf("Starbucks Reserve"), FuzzySearch.rank(listOf(starbucks, other), categories, "starbks").map { it.name })
    }

    @Test
    fun multiTokenQueryMatchesAcrossDifferentFields() {
        val coffeeLisbon = place("Morning Coffee Lab", city = "Lisbon", tags = listOf("wifi"))
        val coffeePorto = place("Morning Coffee Lab", city = "Porto", tags = listOf("wifi"))
        val museumLisbon = place("City Museum", city = "Lisbon")
        val results = FuzzySearch.rank(listOf(coffeeLisbon, coffeePorto, museumLisbon), categories, "coffee lisbon")
        assertEquals(listOf("Lisbon"), results.map { it.city })
        assertEquals("Morning Coffee Lab", results.first().name)
    }

    @Test
    fun everyTokenMustMatch() {
        val placeA = place("Time Out Market", city = "Lisboa", tags = listOf("food"))
        val placeB = place("Time Out Market", city = "Porto", tags = listOf("food"))
        assertEquals(listOf("Time Out Market"), FuzzySearch.rank(listOf(placeA, placeB), categories, "market lisboa").map { it.name })
        assertTrue(FuzzySearch.rank(listOf(placeA, placeB), categories, "market lisboa sushi").isEmpty())
    }

    @Test
    fun searchCoversTagsCategoriesAndPersonalNotes() {
        val placeA = place(
            "Casa do Bairro", city = "Lisboa", tags = listOf("brunch", "terrace"),
            categoryIds = listOf("c1"), note = "Ask for the corner table by the window"
        )
        val placeB = place("Quinta Verde", city = "Sintra", categoryIds = listOf("c2"), note = "Bring a picnic blanket")
        val all = listOf(placeA, placeB)

        assertEquals(listOf("Casa do Bairro"), FuzzySearch.rank(all, categories, "terrace").map { it.name })
        assertEquals(listOf("Casa do Bairro"), FuzzySearch.rank(all, categories, "brnch").map { it.name })
        assertEquals(listOf("Quinta Verde"), FuzzySearch.rank(all, categories, "outdoors").map { it.name })
        assertEquals(listOf("Quinta Verde"), FuzzySearch.rank(all, categories, "picnic").map { it.name })
        assertEquals(listOf("Casa do Bairro"), FuzzySearch.rank(all, categories, "corner wndow").map { it.name })
    }

    @Test
    fun importedNoteIsSearchableAfterEditsAndNameBeatsNote() {
        val placeA = place("Old Bookshop", city = "Lisboa", note = "Updated lunch plan", importedNote = "Original recommendation from Marta")
        assertEquals(listOf("Old Bookshop"), FuzzySearch.rank(listOf(placeA), categories, "marta").map { it.name })
        assertEquals(listOf("Old Bookshop"), FuzzySearch.rank(listOf(placeA), categories, "lunch").map { it.name })

        val nameMatch = place("Coffee Corner", city = "Lisboa")
        val noteMatch = place("Corner Shop", city = "Lisboa", note = "good coffee beans")
        val results = FuzzySearch.rank(listOf(noteMatch, nameMatch), categories, "coffee")
        assertEquals("Coffee Corner", results.first().name)
        assertEquals(2, results.size)
    }

    @Test
    fun emptyQueryReturnsNewestFirst() {
        val older = Place(name = "Older", createdAt = 100, updatedAt = 100)
        val newer = Place(name = "Newer", createdAt = 200, updatedAt = 200)
        assertEquals(listOf("Newer", "Older"), FuzzySearch.rank(listOf(older, newer), categories, "   ").map { it.name })
    }

    @Test
    fun shortTokensDoNotUseEditDistance() {
        assertEquals(0.0, FuzzySearch.fieldScore("cat", "cut"), 0.0)
        assertEquals(1.25, FuzzySearch.fieldScore("cat", "category"), 0.0)
        assertEquals(1.0, FuzzySearch.fieldScore("cat", "bobcat"), 0.0)
        assertTrue(FuzzySearch.fieldScore("brnch", "brunch") > 0)
        assertEquals(0.0, FuzzySearch.fieldScore("xyz", "brunch"), 0.0)
        assertEquals(1, FuzzySearch.damerauLevenshtein("lisobn", "lisbon"))
        assertEquals(1, FuzzySearch.damerauLevenshtein("belm", "belem"))
        assertNull(FuzzySearch.subsequenceDensity("xyz", "brunch"))
    }
}
