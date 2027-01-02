import Foundation

enum TextNormalizer {
    private static let posix = Locale(identifier: "en_US_POSIX")

    /// Case- and diacritic-insensitive text used for search keys and duplicate checks.
    static func fold(_ value: String) -> String {
        var text = value.folding(
            options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive],
            locale: posix
        )
        let replacements: [(String, String)] = [
            ("ı", "i"), ("İ", "i"), ("ß", "ss"), ("æ", "ae"), ("œ", "oe"),
            ("ø", "o"), ("đ", "d"), ("ł", "l")
        ]
        for (needle, replacement) in replacements {
            text = text.replacingOccurrences(of: needle, with: replacement)
        }
        return text.lowercased(with: posix)
    }

    static func tokens(_ value: String) -> [String] {
        fold(value)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    static func phrase(_ value: String) -> String {
        tokens(value).joined(separator: " ")
    }
}

enum PlaceSource: String, Codable, Hashable, Sendable {
    case manual
    case share
    case takeoutCSV
    case takeoutJSON
    case sample

    var label: String {
        switch self {
        case .manual: return "Added manually"
        case .share: return "Shared to Spotmark"
        case .takeoutCSV: return "Google Takeout list"
        case .takeoutJSON: return "Google Takeout saved places"
        case .sample: return "Sample library"
        }
    }
}

struct Category: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var colorHex: String
    var createdAt: Date
}

struct Place: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var city: String
    var address: String
    var latitude: Double?
    var longitude: Double?
    var placeId: String
    var featureId: String
    var featureKey: String
    var sourceURL: String
    var note: String
    var importedNote: String
    var tags: [String]
    var categoryIds: [String]
    var createdAt: Date
    var updatedAt: Date
    var source: PlaceSource
    var needsReview: Bool

    init(
        id: String = UUID().uuidString,
        name: String,
        city: String = "",
        address: String = "",
        latitude: Double? = nil,
        longitude: Double? = nil,
        placeId: String = "",
        featureId: String = "",
        featureKey: String = "",
        sourceURL: String = "",
        note: String = "",
        importedNote: String = "",
        tags: [String] = [],
        categoryIds: [String] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        source: PlaceSource = .manual,
        needsReview: Bool = false
    ) {
        self.id = id
        self.name = name
        self.city = city
        self.address = address
        self.latitude = latitude
        self.longitude = longitude
        self.placeId = placeId
        self.featureId = featureId
        self.featureKey = featureKey
        self.sourceURL = sourceURL
        self.note = note
        self.importedNote = importedNote
        self.tags = tags
        self.categoryIds = categoryIds
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.source = source
        self.needsReview = needsReview
    }

    var hasCoordinates: Bool {
        guard let latitude, let longitude else { return false }
        return PlaceCoordinate.isValid(latitude: latitude, longitude: longitude)
    }

    var coordinate: PlaceCoordinate? {
        guard let latitude, let longitude, PlaceCoordinate.isValid(latitude: latitude, longitude: longitude) else {
            return nil
        }
        return PlaceCoordinate(latitude: latitude, longitude: longitude)
    }

    /// Metadata the user can fill in from the detail editor.
    var missingMetadataLabels: [String] {
        var labels: [String] = []
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { labels.append("name") }
        if city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { labels.append("city") }
        if !hasCoordinates { labels.append("coordinates") }
        if placeId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { labels.append("Place ID") }
        if sourceURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { labels.append("link") }
        return labels
    }

    var displayLocation: String {
        if !city.isEmpty && !address.isEmpty {
            return address.localizedCaseInsensitiveContains(city) ? address : "\(city) · \(address)"
        }
        if !city.isEmpty { return city }
        if !address.isEmpty { return address }
        if let coordinate {
            return String(
                format: "%.4f, %.4f",
                locale: Locale(identifier: "en_US_POSIX"),
                coordinate.latitude,
                coordinate.longitude
            )
        }
        return ""
    }

    var noteWasEdited: Bool {
        !importedNote.isEmpty && note != importedNote
    }

    static func cleanTag(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "#"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func uniqueTags(_ tags: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for tag in tags {
            let clean = cleanTag(tag)
            guard !clean.isEmpty else { continue }
            let key = TextNormalizer.fold(clean)
            if seen.insert(key).inserted { result.append(clean) }
        }
        return result
    }

    static func splitTags(_ text: String) -> [String] {
        let parts = text.components(separatedBy: CharacterSet(charactersIn: ",;\n"))
        return uniqueTags(parts)
    }
}

struct PlaceCoordinate: Hashable, Sendable {
    let latitude: Double
    let longitude: Double

    static func isValid(latitude: Double, longitude: Double) -> Bool {
        guard latitude.isFinite, longitude.isFinite else { return false }
        guard (-90...90).contains(latitude), (-180...180).contains(longitude) else { return false }
        // Takeout has a known bug that exports missing positions as [0, 0].
        if abs(latitude) < 0.000_001 && abs(longitude) < 0.000_001 { return false }
        return true
    }

    static func parseLatLng(_ text: String) -> PlaceCoordinate? {
        let parts = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard parts.count == 2, let lat = Double(parts[0]), let lng = Double(parts[1]) else { return nil }
        guard isValid(latitude: lat, longitude: lng) else { return nil }
        return PlaceCoordinate(latitude: lat, longitude: lng)
    }

    func distanceMeters(to other: PlaceCoordinate) -> Double {
        let earthRadius = 6_371_000.0
        let lat1 = latitude * .pi / 180
        let lat2 = other.latitude * .pi / 180
        let dLat = (other.latitude - latitude) * .pi / 180
        let dLng = (other.longitude - longitude) * .pi / 180
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(lat1) * cos(lat2) * sin(dLng / 2) * sin(dLng / 2)
        return earthRadius * 2 * atan2(sqrt(a), sqrt(1 - a))
    }
}

struct Catalog: Codable, Sendable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int
    var places: [Place]
    var categories: [Category]

    init(schemaVersion: Int = Catalog.currentSchemaVersion, places: [Place] = [], categories: [Category] = []) {
        self.schemaVersion = schemaVersion
        self.places = places
        self.categories = categories
    }

    func category(for id: String) -> Category? {
        categories.first { $0.id == id }
    }

    func categories(for place: Place) -> [Category] {
        place.categoryIds.compactMap { category(for: $0) }
    }

    func allTags() -> [String] {
        Place.uniqueTags(places.flatMap(\.tags)).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }
}

enum CategoryPalette {
    /// Shared palette used for Spotmark lists. Colors are warm and readable on the paper background.
    static let colors: [String] = [
        "#D9552A", "#1F6F63", "#C28A1A", "#5773C7",
        "#B54D77", "#5E8C4A", "#7A5BA6", "#2F7E9E"
    ]

    static let starter: [(name: String, colorHex: String)] = [
        ("Want to go", "#D9552A"),
        ("Favorites", "#B54D77"),
        ("Food & drink", "#C28A1A"),
        ("Outdoors", "#5E8C4A")
    ]

    static func makeStarterCategories(now: Date = Date()) -> [Category] {
        starter.map { Category(id: UUID().uuidString, name: $0.name, colorHex: $0.colorHex, createdAt: now) }
    }

    /// Stable colors for the starter lists and Takeout's starred list, so the two most common
    /// lists never collide visually. Everything else gets a deterministic FNV-1a palette color.
    static let preferredNameColors: [String: String] = [
        "want to go": "#D9552A",
        "favorites": "#B54D77",
        "food & drink": "#C28A1A",
        "outdoors": "#5E8C4A",
        "starred places": "#5773C7"
    ]

    /// FNV-1a over the folded name keeps color choices deterministic for imported lists.
    static func colorHex(forName name: String) -> String {
        let key = TextNormalizer.fold(name).trimmed
        if let preferred = preferredNameColors[key] { return preferred }
        let bytes = Array(key.utf8)
        var hash: UInt32 = 2_166_136_261
        for byte in bytes {
            hash ^= UInt32(byte)
            hash = hash &* 16_777_619
        }
        return colors[Int(hash % UInt32(colors.count))]
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

extension Date {
    static func iso8601String(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }
}
