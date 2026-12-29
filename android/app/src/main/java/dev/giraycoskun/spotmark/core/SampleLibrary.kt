package dev.giraycoskun.spotmark.core

import android.content.Context

object SampleLibrary {
    /**
     * Loads the synthetic Takeout sample set from app assets. Edge-case fixtures are excluded
     * from the default library so the one-tap demo matches the README's 12-rows-to-8-places story.
     */
    fun bundledFiles(context: Context, includeEdgeCases: Boolean = false): List<ImportFile> {
        val assets = context.assets
        val collected = mutableListOf<Pair<String, ImportFile>>()

        fun walk(path: String) {
            val children = try {
                assets.list(path)
            } catch (_: Exception) {
                null
            } ?: return
            for (child in children) {
                val full = if (path.isEmpty()) child else "$path/$child"
                val grandchildren = try {
                    assets.list(full)
                } catch (_: Exception) {
                    null
                }
                if (!grandchildren.isNullOrEmpty()) {
                    walk(full)
                } else {
                    val lower = child.lowercase()
                    if (!lower.endsWith(".csv") && !lower.endsWith(".json")) continue
                    if (!includeEdgeCases && full.contains("Edge cases", ignoreCase = true)) continue
                    val bytes = try {
                        assets.open(full).use { it.readBytes() }
                    } catch (_: Exception) {
                        continue
                    }
                    collected += full to ImportFile(child, bytes)
                }
            }
        }

        walk("takeout")
        collected.sortBy { it.first.lowercase() }
        return collected.map { it.second }
    }
}
