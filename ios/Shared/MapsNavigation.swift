import Foundation

/// Builds the Google Maps universal links Spotmark hands off to the installed Google Maps app.
enum GoogleMapsNavigation {
    static func placeURL(for place: Place) -> URL? {
        var items: [URLQueryItem] = [URLQueryItem(name: "api", value: "1")]
        if let coordinate = place.coordinate {
            items.append(URLQueryItem(name: "query", value: "\(format(coordinate.latitude)),\(format(coordinate.longitude))"))
        } else {
            let query = destinationText(for: place)
            guard !query.isEmpty else { return nil }
            items.append(URLQueryItem(name: "query", value: query))
        }
        if !place.placeId.trimmed.isEmpty {
            items.append(URLQueryItem(name: "query_place_id", value: place.placeId.trimmed))
        }
        return components(path: "/maps/search/", items: items)
    }

    /// Directions handoff. This opens Google Maps with the place set as the destination.
    static func navigationURL(for place: Place) -> URL? {
        var items: [URLQueryItem] = [URLQueryItem(name: "api", value: "1")]
        if let coordinate = place.coordinate {
            items.append(URLQueryItem(name: "destination", value: "\(format(coordinate.latitude)),\(format(coordinate.longitude))"))
        } else {
            let destination = destinationText(for: place)
            guard !destination.isEmpty else { return nil }
            items.append(URLQueryItem(name: "destination", value: destination))
        }
        if !place.placeId.trimmed.isEmpty {
            items.append(URLQueryItem(name: "destination_place_id", value: place.placeId.trimmed))
        }
        items.append(URLQueryItem(name: "travelmode", value: "driving"))
        return components(path: "/maps/dir/", items: items)
    }

    static func destinationText(for place: Place) -> String {
        let name = place.name.trimmed
        let city = place.city.trimmed
        if !name.isEmpty && !city.isEmpty && !TextNormalizer.fold(name).contains(TextNormalizer.fold(city)) {
            return "\(name), \(city)"
        }
        if !name.isEmpty { return name }
        if !place.address.trimmed.isEmpty { return place.address.trimmed }
        if !place.placeId.trimmed.isEmpty { return "Google Maps place \(place.placeId.trimmed)" }
        return ""
    }

    private static func format(_ value: Double) -> String {
        String(format: "%.6f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    private static func components(path: String, items: [URLQueryItem]) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "www.google.com"
        components.path = path
        components.queryItems = items
        return components.url
    }
}
