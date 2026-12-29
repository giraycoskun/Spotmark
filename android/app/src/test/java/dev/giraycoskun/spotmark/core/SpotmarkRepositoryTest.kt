package dev.giraycoskun.spotmark.core

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class SpotmarkRepositoryTest {
    @get:Rule
    val tempFolder = TemporaryFolder()

    private fun catalogFile() = File(tempFolder.newFolder(), "catalog.json")

    private fun sampleEntry(
        name: String = "Cafe Test",
        placeId: String = "",
        featureKey: String = "",
        sourceUrl: String = "https://www.google.com/maps/place/Cafe+Test",
        latitude: Double? = 38.71,
        longitude: Double? = -9.14,
        note: String = "",
        tags: List<String> = emptyList()
    ) = ImportedPlace(
        name = name, latitude = latitude, longitude = longitude, placeId = placeId,
        featureKey = featureKey, sourceURL = sourceUrl, note = note, tags = tags,
        source = PlaceSource.TAKEOUT_CSV
    )

    @Test
    fun importPersistsCatalogAndMergesCategoriesTagsAndNotes() {
        val file = catalogFile()
        val repo = SpotmarkRepository(file, seedStarterCategories = false)
        assertTrue(repo.catalog.places.isEmpty())
        assertTrue(repo.catalog.categories.isEmpty())

        val batch = TakeoutImporter.buildBatch(TestFixtures.files())
        assertEquals(ImportSummary(8, 0), repo.importBatch(batch))
        assertEquals(8, repo.catalog.places.size)
        assertEquals(setOf("Starred places", "Want to go"), repo.catalog.categories.map { it.name }.toSet())
        val starred = repo.category("Starred places")!!
        assertEquals("#5773C7", starred.colorHex)

        val timeOut = repo.catalog.places.first { it.name == "Time Out Market Lisboa" }
        assertEquals(listOf("Starred places", "Want to go"), repo.catalog.categoriesFor(timeOut).map { it.name }.sorted())
        assertEquals(setOf("food", "market", "friends"), timeOut.tags.toSet())
        assertEquals(timeOut.note, timeOut.importedNote)
        assertTrue(timeOut.note.contains("Shared with Sam"))
        assertTrue(timeOut.note.contains("go hungry"))

        val reloaded = SpotmarkRepository(file, seedStarterCategories = false)
        assertEquals(8, reloaded.catalog.places.size)
        assertEquals(2, reloaded.catalog.categories.size)
        val reloadedTimeOut = reloaded.catalog.places.first { it.name == "Time Out Market Lisboa" }
        assertEquals(timeOut.note, reloadedTimeOut.note)
        assertEquals(timeOut.categoryIds, reloadedTimeOut.categoryIds)
        assertEquals(38.70692, reloadedTimeOut.coordinate!!.latitude, 0.00001)
    }

    @Test
    fun reimportUpdatesWithoutDuplicatingOrRepeatingNotes() {
        val repo = SpotmarkRepository(catalogFile(), seedStarterCategories = false)
        val batch = TakeoutImporter.buildBatch(TestFixtures.files())
        assertEquals(8, repo.importBatch(batch).added)
        val before = repo.catalog.places.first { it.name == "Time Out Market Lisboa" }

        assertEquals(ImportSummary(0, 8), repo.impact(batch))
        assertEquals(ImportSummary(0, 8), repo.importBatch(batch))
        assertEquals(8, repo.catalog.places.size)
        val after = repo.catalog.places.first { it.name == "Time Out Market Lisboa" }
        assertEquals(before.note, after.note)
        assertEquals(before.importedNote, after.importedNote)
        assertEquals(before.categoryIds.toSet(), after.categoryIds.toSet())
        assertEquals(before.id, after.id)
    }

    @Test
    fun userEditedNoteIsKeptWhenFutureImportsAddNotes() {
        val repo = SpotmarkRepository(catalogFile(), seedStarterCategories = false)
        val batch = TakeoutImporter.buildBatch(TestFixtures.files())
        repo.importBatch(batch)
        val timeOut = repo.catalog.places.first { it.name == "Time Out Market Lisboa" }
        val originalImported = timeOut.importedNote
        repo.updatePlace(timeOut.copy(note = "My own note about the market"))

        repo.importBatch(batch)
        val updated = repo.catalog.places.first { it.name == "Time Out Market Lisboa" }
        assertTrue(updated.note.contains("My own note about the market"))
        assertEquals(originalImported, updated.importedNote)
        assertTrue(updated.noteWasEdited)
        assertEquals(1, updated.note.split("My own note about the market").size - 1)
    }

    @Test
    fun manualPlaceValidationAndCategoryDeletion() {
        val repo = SpotmarkRepository(catalogFile(), seedStarterCategories = false)
        val coffee = repo.addCategory("Coffee")!!
        assertEquals(coffee.id, repo.category("coffee")!!.id)
        assertEquals(1, repo.catalog.categories.size)

        var manual = Place(
            name = "  Manual Cafe  ",
            city = "Lisboa",
            latitude = 38.7223,
            longitude = -9.1393,
            tags = listOf("#Coffee", "coffee", "morning"),
            categoryIds = listOf(coffee.id),
            source = PlaceSource.MANUAL
        )
        val saved = repo.addManualPlace(manual)
        assertEquals("Manual Cafe", saved.name)
        assertEquals(listOf("Coffee", "morning"), saved.tags)
        assertEquals(1, repo.catalog.places.size)

        assertEquals(StoreException.EmptyName, runCatching { repo.updatePlace(saved.copy(name = "   ")) }.exceptionOrNull())
        assertEquals(
            StoreException.InvalidCoordinates,
            runCatching { repo.addManualPlace(saved.copy(id = "new", latitude = 38.7, longitude = null)) }.exceptionOrNull()
        )

        repo.updatePlace(saved.copy(needsReview = true, tags = listOf("morning", "morning")))
        val updated = repo.place(saved.id)!!
        assertFalse(updated.needsReview)
        assertEquals(listOf("morning"), updated.tags)

        repo.deleteCategory(coffee.id)
        assertTrue(repo.catalog.categories.isEmpty())
        assertEquals(emptyList<String>(), repo.place(saved.id)!!.categoryIds)
        assertEquals(1, repo.catalog.places.size)
    }

    @Test
    fun deletePlaceAndResetRestoreStarterLists() {
        val repo = SpotmarkRepository(catalogFile(), seedStarterCategories = false)
        val saved = repo.addManualPlace(Place(name = "Temporary", latitude = 41.0, longitude = 29.0))
        repo.deletePlace(saved.id)
        assertTrue(repo.catalog.places.isEmpty())

        repo.resetAll()
        assertTrue(repo.catalog.places.isEmpty())
        assertEquals(CategoryPalette.starter.map { it.first }, repo.catalog.categories.map { it.name })
        assertEquals(CategoryPalette.starter.map { it.second }.toSet(), repo.catalog.categories.map { it.colorHex }.toSet())
    }

    @Test
    fun sharedPlaceSaveAddsThenMergesByPlaceId() {
        val repo = SpotmarkRepository(catalogFile(), seedStarterCategories = true)
        val trip = repo.addCategory("Trip")!!
        val first = sampleEntry(
            name = "Museum One", placeId = "ChIJN1t_tDeuEmsRUsoyG83frY4",
            note = "See the roof", tags = listOf("art")
        )
        assertEquals(ShareSaveOutcome.ADDED, repo.saveSharedPlace(first, listOf(trip.id)))
        val second = sampleEntry(
            name = "Museum One", placeId = "ChIJN1t_tDeuEmsRUsoyG83frY4",
            note = "Closed on Mondays", tags = listOf("art", "rainy day")
        )
        assertEquals(ShareSaveOutcome.MERGED, repo.saveSharedPlace(second, listOf(trip.id)))
        assertEquals(1, repo.catalog.places.size)
        val merged = repo.catalog.places.first()
        assertEquals(setOf("art", "rainy day"), merged.tags.toSet())
        assertTrue(merged.note.contains("See the roof"))
        assertTrue(merged.note.contains("Closed on Mondays"))
        assertEquals(listOf(trip.id), merged.categoryIds)
        assertEquals(StoreException.EmptyName, runCatching { repo.saveSharedPlace(second.copy(name = "   "), emptyList()) }.exceptionOrNull())
    }

    @Test
    fun ambiguousShareCanBeSavedNeedsReviewAndClearedByEdit() {
        val repo = SpotmarkRepository(catalogFile(), seedStarterCategories = false)
        val ambiguous = sampleEntry(
            name = "Needs a home", sourceUrl = "https://maps.app.goo.gl/abc",
            latitude = null, longitude = null
        ).copy(needsReview = true)
        assertEquals(ShareSaveOutcome.ADDED, repo.saveSharedPlace(ambiguous, emptyList()))
        val saved = repo.catalog.places.first()
        assertTrue(saved.needsReview)
        assertFalse(saved.hasCoordinates)
        assertTrue(saved.city.isEmpty())

        repo.updatePlace(
            saved.copy(
                name = "Actual Place", city = "Lisboa", latitude = 38.7, longitude = -9.14,
                placeId = "ChIJN1t_tDeuEmsRUsoyG83frY4"
            )
        )
        val updated = repo.place(saved.id)!!
        assertFalse(updated.needsReview)
        assertEquals("Lisboa", updated.city)
        assertEquals("ChIJN1t_tDeuEmsRUsoyG83frY4", updated.placeId)
    }

    @Test
    fun starterCategoriesAndDeterministicPalette() {
        val repo = SpotmarkRepository(catalogFile(), seedStarterCategories = true)
        assertEquals(listOf("Want to go", "Favorites", "Food & drink", "Outdoors"), repo.catalog.categories.map { it.name })
        assertEquals(CategoryPalette.colorHex("Food & Drink"), CategoryPalette.colorHex("food & drink"))
        assertEquals(CategoryPalette.colorHex("Belém"), CategoryPalette.colorHex("BELEM"))
        assertTrue(CategoryPalette.colors.contains(CategoryPalette.colorHex("Anything New")))
        assertNotNull(repo.category("Outdoors"))
    }
}
