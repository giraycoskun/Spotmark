package dev.giraycoskun.spotmark.ui

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.Toast
import dev.giraycoskun.spotmark.core.GoogleMapsNavigation
import dev.giraycoskun.spotmark.core.Place

object MapsLauncher {
    private const val MAPS_PACKAGE = "com.google.android.apps.maps"

    fun isGoogleMapsInstalled(context: Context): Boolean {
        return try {
            context.packageManager.getPackageInfo(MAPS_PACKAGE, 0)
            true
        } catch (_: Exception) {
            false
        }
    }

    /** One tap opens Google Maps directly in navigation when the app is installed and coords exist. */
    fun openNavigation(context: Context, place: Place): Boolean {
        if (isGoogleMapsInstalled(context) && place.coordinate != null) {
            val appUri = GoogleMapsNavigation.appNavigationUri(place)
            if (appUri != null && launch(context, Intent(Intent.ACTION_VIEW, Uri.parse(appUri)).setPackage(MAPS_PACKAGE))) {
                return true
            }
        }
        return openUniversal(context, GoogleMapsNavigation.navigationUrl(place))
    }

    fun openPlace(context: Context, place: Place): Boolean {
        if (isGoogleMapsInstalled(context) && place.coordinate != null) {
            val appUri = GoogleMapsNavigation.appPlaceUri(place)
            if (appUri != null && launch(context, Intent(Intent.ACTION_VIEW, Uri.parse(appUri)).setPackage(MAPS_PACKAGE))) {
                return true
            }
        }
        return openUniversal(context, GoogleMapsNavigation.placeUrl(place))
    }

    fun openUniversal(context: Context, url: String?): Boolean {
        if (url.isNullOrBlank()) {
            Toast.makeText(context, "This place does not have enough information to open Google Maps yet.", Toast.LENGTH_SHORT).show()
            return false
        }
        return launch(context, Intent(Intent.ACTION_VIEW, Uri.parse(url)))
    }

    private fun launch(context: Context, intent: Intent): Boolean {
        return try {
            context.startActivity(intent)
            true
        } catch (_: ActivityNotFoundException) {
            Toast.makeText(context, "No app on this device can open that Google Maps link.", Toast.LENGTH_SHORT).show()
            false
        } catch (_: Exception) {
            Toast.makeText(context, "Google Maps could not be opened.", Toast.LENGTH_SHORT).show()
            false
        }
    }
}
