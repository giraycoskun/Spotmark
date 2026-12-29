package dev.giraycoskun.spotmark

import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import dev.giraycoskun.spotmark.ui.SpotmarkRoot
import dev.giraycoskun.spotmark.ui.SpotmarkTheme
import dev.giraycoskun.spotmark.ui.SpotmarkViewModel

class MainActivity : ComponentActivity() {
    private val viewModel: SpotmarkViewModel by viewModels()

    private var launchTab: String = "places"
    private var launchSearch: String? = null
    private var launchPlaceName: String? = null
    private var launchMapTag: String? = null
    private var launchMapPlaceName: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT)
        )

        // Optional launch extras support deterministic screenshots and manual QA without changing
        // the normal launcher path. Example:
        // adb shell am start -n dev.giraycoskun.spotmark/.MainActivity --ez seed_sample true ...
        if (intent.getBooleanExtra("uitesting_reset", false)) viewModel.resetAll()
        if (intent.getBooleanExtra("seed_sample", false)) {
            val batch = viewModel.sampleBatch(intent.getBooleanExtra("seed_edge_cases", false))
            if (batch.places.isNotEmpty()) viewModel.importBatch(batch)
        }
        launchTab = intent.getStringExtra("tab") ?: "places"
        launchSearch = intent.getStringExtra("search")
        launchPlaceName = intent.getStringExtra("open_place")
        launchMapTag = intent.getStringExtra("map_tag")
        launchMapPlaceName = intent.getStringExtra("map_place")

        handleShareIntent(intent)

        setContent {
            SpotmarkTheme {
                SpotmarkRoot(
                    viewModel = viewModel,
                    initialTab = launchTab,
                    initialSearch = launchSearch,
                    initialPlaceName = launchPlaceName,
                    initialMapTag = launchMapTag,
                    initialMapPlaceName = launchMapPlaceName
                )
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleShareIntent(intent)
    }

    override fun onResume() {
        super.onResume()
        viewModel.reload()
    }

    private fun handleShareIntent(intent: Intent?) {
        if (intent?.action != Intent.ACTION_SEND) return
        val type = intent.type ?: return
        if (!type.startsWith("text/")) return
        val text = intent.getStringExtra(Intent.EXTRA_TEXT).orEmpty().trim()
        val subject = intent.getStringExtra(Intent.EXTRA_SUBJECT).orEmpty().trim()
        val combined = listOf(text, subject).filter { it.isNotEmpty() }.joinToString("\n")
        if (combined.isNotEmpty()) {
            viewModel.startShare(combined)
        }
    }
}
