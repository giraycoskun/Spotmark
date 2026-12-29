package dev.giraycoskun.spotmark.core

import java.io.File

object TestFixtures {
    fun fixtureRoot(): File {
        val url = TestFixtures::class.java.classLoader.getResource("takeout")
            ?: error("Fixture folder missing from test resources")
        return File(url.toURI())
    }

    fun files(includeEdgeCases: Boolean = false): List<ImportFile> {
        val root = fixtureRoot()
        return root.walkTopDown()
            .filter { it.isFile && (it.extension.equals("csv", true) || it.extension.equals("json", true)) }
            .filter { includeEdgeCases || !it.relativeTo(root).invariantSeparatorsPath.contains("Edge cases", ignoreCase = true) }
            .sortedBy { it.relativeTo(root).invariantSeparatorsPath.lowercase() }
            .map { ImportFile(it.name, it.readBytes()) }
            .toList()
    }
}
