import Foundation

struct ImportFile: Sendable {
    let name: String
    let data: Data

    init(name: String, data: Data) {
        self.name = name
        self.data = data
    }

    /// Reads a file returned by the document picker. Security-scoped URLs from Files,
    /// iCloud Drive and other providers must be read through a file coordinator; a
    /// coordinated read also downloads iCloud placeholders.
    init?(url: URL) {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        var coordinatorError: NSError?
        var loadedData: Data?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinatorError) { coordinatedURL in
            loadedData = try? Data(contentsOf: coordinatedURL)
        }
        guard coordinatorError == nil, let loadedData else { return nil }
        self.name = url.lastPathComponent
        self.data = loadedData
    }

    static func load(from urls: [URL]) -> (files: [ImportFile], unreadable: Int) {
        var files: [ImportFile] = []
        var unreadable = 0
        for url in urls {
            if let file = ImportFile(url: url) {
                files.append(file)
            } else {
                unreadable += 1
            }
        }
        return (files, unreadable)
    }
}

struct ImportedPlace: Sendable, Equatable {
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
    var tags: [String]
    var categoryNames: [String]
    var source: PlaceSource
    var needsReview: Bool

    var coordinate: PlaceCoordinate? {
        guard let latitude, let longitude,
              PlaceCoordinate.isValid(latitude: latitude, longitude: longitude) else { return nil }
        return PlaceCoordinate(latitude: latitude, longitude: longitude)
    }

    var normalizedName: String { TextNormalizer.phrase(name) }

    var sourceKey: String {
        var value = sourceURL.trimmed.lowercased()
        while value.hasSuffix("/") { value.removeLast() }
        return value
    }

    func matches(_ other: ImportedPlace) -> Bool {
        if !placeId.isEmpty, placeId == other.placeId { return true }
        if !featureKey.isEmpty, featureKey == other.featureKey { return true }
        if !sourceKey.isEmpty, sourceKey == other.sourceKey { return true }
        if !normalizedName.isEmpty, normalizedName == other.normalizedName {
            if let left = coordinate, let right = other.coordinate,
               left.distanceMeters(to: right) <= 30 {
                return true
            }
            if coordinate == nil, other.coordinate == nil,
               placeId.isEmpty, other.placeId.isEmpty,
               featureKey.isEmpty, other.featureKey.isEmpty,
               sourceKey.isEmpty, other.sourceKey.isEmpty {
                return true
            }
        }
        return false
    }

    mutating func merge(_ incoming: ImportedPlace) {
        if name.isEmpty { name = incoming.name }
        if city.isEmpty { city = incoming.city }
        if address.isEmpty { address = incoming.address }
        if !hasCoordinates, incoming.hasCoordinates {
            latitude = incoming.latitude
            longitude = incoming.longitude
        }
        if placeId.isEmpty { placeId = incoming.placeId }
        if featureId.isEmpty { featureId = incoming.featureId }
        if featureKey.isEmpty { featureKey = incoming.featureKey }
        if sourceURL.isEmpty { sourceURL = incoming.sourceURL }
        note = ImportedPlace.appendNote(note, incoming.note)
        tags = Place.uniqueTags(tags + incoming.tags)
        categoryNames = ImportedPlace.uniqueNames(categoryNames + incoming.categoryNames)
        needsReview = needsReview && incoming.needsReview
    }

    var hasCoordinates: Bool { coordinate != nil }

    static func appendNote(_ existing: String, _ incoming: String) -> String {
        let left = existing.trimmed
        let right = incoming.trimmed
        guard !right.isEmpty else { return left }
        guard !left.isEmpty else { return right }
        if left.compare(right, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame { return left }
        if left.localizedCaseInsensitiveContains(right) { return left }
        return left + "\n" + right
    }

    static func uniqueNames(_ names: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for name in names {
            let clean = name.trimmed
            guard !clean.isEmpty else { continue }
            let key = TextNormalizer.fold(clean)
            if seen.insert(key).inserted { result.append(clean) }
        }
        return result
    }
}

struct ImportBatch: Sendable {
    var places: [ImportedPlace]
    var issues: [String]
    var fileNames: [String]
    var rawRows: Int
    var mergedInBatch: Int
    var skippedRows: Int

    var categoryNames: [String] {
        ImportedPlace.uniqueNames(places.flatMap(\.categoryNames))
    }
}

struct FileParseResult: Sendable {
    var places: [ImportedPlace]
    var issues: [String]
    var rawRows: Int
    var skippedRows: Int
}

enum TakeoutImporter {
    // MARK: Batch

    static func buildBatch(files: [ImportFile], sourceOverride: PlaceSource? = nil) -> ImportBatch {
        var batch = ImportBatch(places: [], issues: [], fileNames: [], rawRows: 0, mergedInBatch: 0, skippedRows: 0)
        var totalEntries = 0
        for file in files {
            batch.fileNames.append(file.name)
            let result = parseFile(name: file.name, data: file.data)
            batch.rawRows += result.rawRows
            batch.skippedRows += result.skippedRows
            batch.issues.append(contentsOf: result.issues)
            for var entry in result.places {
                if let sourceOverride { entry.source = sourceOverride }
                totalEntries += 1
                if let index = batch.places.firstIndex(where: { $0.matches(entry) }) {
                    batch.places[index].merge(entry)
                } else {
                    batch.places.append(entry)
                }
            }
        }
        batch.mergedInBatch = max(0, totalEntries - batch.places.count)
        return batch
    }

    static func parseFile(name: String, data: Data) -> FileParseResult {
        let baseName = fileNameWithoutExtension(name)
        guard var text = decodeText(data) else {
            return FileParseResult(places: [], issues: ["\(baseName): the file is not readable text."], rawRows: 0, skippedRows: 0)
        }
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: "\u{FEFF}"))
        let trimmed = text.trimmed
        guard !trimmed.isEmpty else {
            return FileParseResult(places: [], issues: ["\(baseName): the file is empty."], rawRows: 0, skippedRows: 0)
        }
        if trimmed.hasPrefix("{") || trimmed.hasPrefix("[") {
            return parseJSON(text: trimmed, baseName: baseName)
        }
        return parseCSV(text: text, baseName: baseName)
    }

    static func fileNameWithoutExtension(_ name: String) -> String {
        let last = name.split(separator: "/").last.map(String.init) ?? name
        let base = (last as NSString).deletingPathExtension.trimmed
        return base.isEmpty ? "Imported" : base
    }

    private static func decodeText(_ data: Data) -> String? {
        if let value = String(data: data, encoding: .utf8) { return value }
        return String(data: data, encoding: .isoLatin1)
    }

    // MARK: CSV

    static func parseCSV(text: String, baseName: String) -> FileParseResult {
        let rows = CSV.parse(text).filter { row in row.contains { !$0.trimmed.isEmpty } }
        guard let header = rows.first, header.count >= 2 else {
            return FileParseResult(places: [], issues: ["\(baseName): no CSV table was found."], rawRows: 0, skippedRows: 0)
        }
        let dataRows = Array(rows.dropFirst())
        let columns = CSVColumns(header: header, dataRows: dataRows)
        guard columns.urlIndex != nil else {
            return FileParseResult(places: [], issues: ["\(baseName): no URL column was found; export a Saved list CSV from Google Takeout."], rawRows: dataRows.count, skippedRows: dataRows.count)
        }

        var places: [ImportedPlace] = []
        var issues: [String] = []
        var skipped = 0
        let listName = baseName

        for (offset, rawRow) in dataRows.enumerated() {
            var row = rawRow
            if let urlIndex = columns.urlIndex {
                let extra = row.count - header.count
                if extra > 0, urlIndex + extra < row.count,
                   row[urlIndex].trimmed.lowercased().hasPrefix("http") {
                    let joined = row[urlIndex...(urlIndex + extra)]
                        .map(\.trimmed)
                        .joined(separator: ",")
                    row.replaceSubrange(urlIndex...(urlIndex + extra), with: [joined])
                }
            }

            func cell(_ index: Int?) -> String {
                guard let index, index >= 0, index < row.count else { return "" }
                return row[index].trimmed
            }

            let rawURL = cell(columns.urlIndex)
            let rawTitle = cell(columns.titleIndex)
            let rawNote = cell(columns.noteIndex)
            let rawComment = cell(columns.commentIndex)
            let rawAddress = cell(columns.addressIndex)
            let rawTags = cell(columns.tagsIndex)

            var link: ParsedPlaceLink?
            if !rawURL.isEmpty {
                if let extracted = MapsLinkParser.extractURL(from: rawURL) {
                    link = MapsLinkParser.parse(extracted)
                } else {
                    link = .failure(kind: .notMaps, message: "The URL cell is not a web link.")
                }
            }

            var name = rawTitle
            if name.isEmpty, let link, link.kind == .place, let linkName = link.name, !linkName.isEmpty {
                name = linkName
            }
            if name.isEmpty && rawURL.isEmpty {
                skipped += 1
                continue
            }
            if name.isEmpty {
                name = "Unnamed place"
                issues.append("\(baseName) row \(offset + 2): the link did not contain a place name, so it was saved as \"Unnamed place\" for review.")
            }
            let linkIsAmbiguous = link?.kind == .ambiguous
            if linkIsAmbiguous {
                issues.append("\(baseName) row \(offset + 2): \"\(name)\" has a link that does not identify one place; link details were left empty.")
            }

            var entry = ImportedPlace(
                name: name,
                city: "",
                address: rawAddress,
                latitude: nil,
                longitude: nil,
                placeId: "",
                featureId: "",
                featureKey: "",
                sourceURL: rawURL,
                note: ImportedPlace.appendNote(rawNote, rawComment),
                tags: Place.splitTags(rawTags),
                categoryNames: [listName],
                source: .takeoutCSV,
                needsReview: linkIsAmbiguous || (rawTitle.isEmpty && link?.kind != .place)
            )
            if let link, link.kind == .place {
                if entry.address.isEmpty, let address = link.address { entry.address = address }
                if let coordinate = link.coordinate {
                    entry.latitude = coordinate.latitude
                    entry.longitude = coordinate.longitude
                }
                if let placeId = link.placeId, !placeId.isEmpty { entry.placeId = placeId }
                if let featureId = link.featureId, !featureId.isEmpty { entry.featureId = featureId }
                if let featureKey = link.featureKey, !featureKey.isEmpty { entry.featureKey = featureKey }
            }
            if entry.latitude == nil, let recovered = S2CellCoordinate.coordinate(fromFeatureId: entry.featureId) {
                entry.latitude = recovered.latitude
                entry.longitude = recovered.longitude
            }
            if entry.name.trimmed.isEmpty { skipped += 1; continue }
            places.append(entry)
        }

        return FileParseResult(places: places, issues: issues, rawRows: dataRows.count, skippedRows: skipped)
    }

    private struct CSVColumns {
        let titleIndex: Int?
        let noteIndex: Int?
        let urlIndex: Int?
        let tagsIndex: Int?
        let commentIndex: Int?
        let addressIndex: Int?

        init(header: [String], dataRows: [[String]]) {
            let folded = header.map { TextNormalizer.phrase($0) }

            func first(_ names: [String]) -> Int? {
                for name in names {
                    if let index = folded.firstIndex(of: TextNormalizer.phrase(name)) { return index }
                }
                return nil
            }

            let urlNamed = first(["url", "link", "uri", "web", "website", "bağlantı", "baglanti", "lien", "enlace", "リンク", "링크", "网址"])
            if let urlNamed {
                urlIndex = urlNamed
            } else {
                // Some localized exports keep `URL` as the header but unusual tools rename it. Fall back to data.
                var counts = [Int](repeating: 0, count: header.count)
                for row in dataRows.prefix(5) {
                    for (index, value) in row.enumerated() where index < counts.count {
                        let lower = value.trimmed.lowercased()
                        if lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("www.") || lower.contains("maps.app.goo.gl") {
                            counts[index] += 1
                        }
                    }
                }
                if let best = counts.enumerated().max(by: { $0.element < $1.element }), best.element > 0 {
                    urlIndex = best.offset
                } else {
                    urlIndex = nil
                }
            }

            let resolvedURL = urlIndex
            let titleNamed = first(["title", "name", "place", "place name", "başlık", "baslik", "ad", "isim", "titre", "nom", "título", "titulo", "nombre", "nome", "タイトル", "名前", "제목", "이름"])
            let fallbackTitle = folded.indices.first { $0 != resolvedURL }
            titleIndex = titleNamed ?? fallbackTitle

            let noteNamed = first(["note", "notes", "not", "notlar", "notu", "nota", "notas", "mémo", "memo", "メモ", "노트", "notiz", "notizie"])
            if let noteNamed {
                noteIndex = noteNamed
            } else if let titleIndex, titleIndex + 1 < header.count, titleIndex + 1 != resolvedURL {
                noteIndex = titleIndex + 1
            } else {
                noteIndex = nil
            }

            let addressNamed = first(["address", "adres", "adresse", "anschrift", "indirizzo", "dirección", "direccion", "endereço", "endereco", "住所", "주소", "адрес"])
            addressIndex = addressNamed

            var tags = first(["tags", "tag", "etiket", "etiketler", "étiquettes", "etiquettes", "etiquetas", "etiqueta", "タグ", "태그"])
            var comment = first(["comment", "comments", "yorum", "yorumlar", "commentaire", "commentaires", "comentario", "comentarios", "commento", "kommentar", "コメント", "코멘트"])

            // Takeout historically writes Title,Note,URL,Tags,Comment without localized headers.
            if tags == nil, addressNamed == nil, resolvedURL == 2, header.count == 5 || header.count == 4 {
                let candidate = 3
                if candidate != resolvedURL, candidate != titleIndex, candidate != noteIndex, candidate != addressNamed {
                    tags = candidate
                }
            }
            if comment == nil, tags != nil, addressNamed == nil, resolvedURL == 2, header.count == 5 {
                let candidate = 4
                if candidate != resolvedURL, candidate != titleIndex, candidate != noteIndex, candidate != tags {
                    comment = candidate
                }
            }
            tagsIndex = tags
            commentIndex = comment
        }
    }

    // MARK: JSON

    static func parseJSON(text: String, baseName: String) -> FileParseResult {
        guard let data = text.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
            return FileParseResult(places: [], issues: ["\(baseName): the JSON file could not be parsed."], rawRows: 0, skippedRows: 0)
        }

        if let object = root as? [String: Any] {
            if let features = object["features"] as? [Any] {
                return parseGeoJSON(features: features, baseName: baseName)
            }
            if let places = object["places"] as? [Any] {
                return parseGenericList(places: places, baseName: baseName)
            }
            if let items = object["items"] as? [Any] {
                return parseGenericList(places: items, baseName: baseName)
            }
        }
        if let array = root as? [Any] {
            return parseGenericList(places: array, baseName: baseName)
        }
        return FileParseResult(places: [], issues: ["\(baseName): unsupported JSON shape. Expected Takeout GeoJSON (features) or a list of places."], rawRows: 0, skippedRows: 0)
    }

    private static func parseGeoJSON(features: [Any], baseName: String) -> FileParseResult {
        var places: [ImportedPlace] = []
        var issues: [String] = []
        var skipped = 0

        for (offset, item) in features.enumerated() {
            guard let feature = item as? [String: Any] else { skipped += 1; continue }
            let props = feature["properties"] as? [String: Any] ?? [:]
            let location = props["location"] as? [String: Any] ?? [:]

            var name = string(location, ["name", "Name"]) ?? string(props, ["name", "Name", "title", "Title", "place_name", "placeName"]) ?? ""
            var address = string(location, ["address", "Address"]) ?? string(props, ["address", "Address"]) ?? ""
            let city = string(props, ["city", "City", "locality"]) ?? string(location, ["city", "locality"]) ?? ""
            let urlString = string(props, ["google_maps_url", "googleMapsUrl", "Google Maps URL", "google_maps_URL", "url", "URL"]) ?? ""
            let note = string(props, ["note", "Note", "comment", "Comment"]) ?? ""
            let listNames = stringList(props["lists"] ?? props["categories"]) ?? stringList(props["list"] ?? props["listName"] ?? props["list_name"] ?? props["category"])
            let categoryNames = (listNames?.isEmpty == false ? listNames! : ["Starred places"])
            let tags = stringList(props["tags"] ?? props["Tags"]) ?? []
            let geometry = feature["geometry"] as? [String: Any]
            var coordinate = geoJSONCoordinate(geometry?["coordinates"])

            let link = urlString.isEmpty ? nil : MapsLinkParser.parse(urlString)
            let linkIsAmbiguous = link?.kind == .ambiguous
            let linkIsPlace = link?.kind == .place

            if coordinate == nil, linkIsPlace, let linkCoordinate = link?.coordinate {
                coordinate = linkCoordinate
            }
            if name.isEmpty, linkIsPlace, let linkName = link?.name, !linkName.isEmpty {
                name = linkName
            }
            if address.isEmpty, linkIsPlace, let linkAddress = link?.address {
                address = linkAddress
            }

            var placeId = string(props, ["placeId", "place_id", "placeID"]) ?? ""
            var featureId = string(props, ["featureId", "feature_id", "ftid"]) ?? ""
            var featureKey = featureId.isEmpty ? "" : (MapsLinkParser.featureKey(fromFeatureId: featureId) ?? "")
            if placeId.isEmpty, linkIsPlace, let value = link?.placeId { placeId = value }
            if featureId.isEmpty, linkIsPlace, let value = link?.featureId { featureId = value }
            if featureKey.isEmpty, linkIsPlace, let value = link?.featureKey { featureKey = value }
            if coordinate == nil, let recovered = S2CellCoordinate.coordinate(fromFeatureId: featureId) {
                coordinate = recovered
            }

            if name.isEmpty && coordinate == nil && placeId.isEmpty && featureId.isEmpty && featureKey.isEmpty {
                skipped += 1
                issues.append("\(baseName) feature \(offset + 1): skipped because it has no name, coordinates, or IDs.")
                continue
            }
            if name.isEmpty {
                name = "Unnamed place"
                issues.append("\(baseName) feature \(offset + 1): no place name was present, so it was saved for review.")
            }
            if linkIsAmbiguous {
                issues.append("\(baseName) feature \(offset + 1): \"\(name)\" has a link that does not identify one place; link details were left empty.")
            }

            places.append(ImportedPlace(
                name: name,
                city: city,
                address: address,
                latitude: coordinate?.latitude,
                longitude: coordinate?.longitude,
                placeId: placeId,
                featureId: featureId,
                featureKey: featureKey,
                sourceURL: urlString,
                note: note,
                tags: tags,
                categoryNames: categoryNames,
                source: .takeoutJSON,
                needsReview: linkIsAmbiguous || (name == "Unnamed place")
            ))
        }
        return FileParseResult(places: places, issues: issues, rawRows: features.count, skippedRows: skipped)
    }

    private static func parseGenericList(places rawPlaces: [Any], baseName: String) -> FileParseResult {
        var places: [ImportedPlace] = []
        var issues: [String] = []
        var skipped = 0

        for (offset, item) in rawPlaces.enumerated() {
            guard let object = item as? [String: Any] else { skipped += 1; continue }
            let location = object["location"] as? [String: Any] ?? [:]
            var name = string(object, ["name", "title", "Title", "place", "placeName"]) ?? string(location, ["name"]) ?? ""
            let address = string(object, ["address", "Address"]) ?? string(location, ["address"]) ?? ""
            let city = string(object, ["city", "City", "locality", "town"]) ?? ""
            let urlString = string(object, ["url", "URL", "link", "google_maps_url", "googleMapsUrl", "mapsUrl"]) ?? ""
            let note = string(object, ["note", "Note", "notes", "comment", "Comment"]) ?? ""
            let categoryNames = stringList(object["lists"] ?? object["categories"] ?? object["list"] ?? object["listName"] ?? object["list_name"] ?? object["category"] ?? object["collection"]) ?? ["Imported"]
            let tags = stringList(object["tags"] ?? object["Tags"]) ?? []

            var coordinate: PlaceCoordinate?
            if let lat = doubleValue(object["lat"] ?? object["latitude"]), let lng = doubleValue(object["lng"] ?? object["lon"] ?? object["longitude"]),
               PlaceCoordinate.isValid(latitude: lat, longitude: lng) {
                coordinate = PlaceCoordinate(latitude: lat, longitude: lng)
            }
            if coordinate == nil {
                let geometry = object["geometry"] as? [String: Any]
                coordinate = geoJSONCoordinate(geometry?["coordinates"] ?? object["coordinates"])
            }

            let link = urlString.isEmpty ? nil : MapsLinkParser.parse(urlString)
            let linkIsAmbiguous = link?.kind == .ambiguous
            let linkIsPlace = link?.kind == .place
            if coordinate == nil, linkIsPlace, let linkCoordinate = link?.coordinate { coordinate = linkCoordinate }
            if name.isEmpty, linkIsPlace, let linkName = link?.name, !linkName.isEmpty { name = linkName }

            var placeId = string(object, ["placeId", "place_id", "placeID"]) ?? ""
            var featureId = string(object, ["featureId", "feature_id", "ftid"]) ?? ""
            var featureKey = featureId.isEmpty ? "" : (MapsLinkParser.featureKey(fromFeatureId: featureId) ?? "")
            if placeId.isEmpty, linkIsPlace, let value = link?.placeId { placeId = value }
            if featureId.isEmpty, linkIsPlace, let value = link?.featureId { featureId = value }
            if featureKey.isEmpty, linkIsPlace, let value = link?.featureKey { featureKey = value }
            if coordinate == nil, let recovered = S2CellCoordinate.coordinate(fromFeatureId: featureId) {
                coordinate = recovered
            }

            if name.isEmpty && coordinate == nil && placeId.isEmpty && featureId.isEmpty && featureKey.isEmpty {
                skipped += 1
                issues.append("\(baseName) item \(offset + 1): skipped because it has no name, coordinates, or IDs.")
                continue
            }
            if name.isEmpty {
                name = "Unnamed place"
                issues.append("\(baseName) item \(offset + 1): no place name was present, so it was saved for review.")
            }
            if linkIsAmbiguous {
                issues.append("\(baseName) item \(offset + 1): \"\(name)\" has a link that does not identify one place; link details were left empty.")
            }

            places.append(ImportedPlace(
                name: name,
                city: city,
                address: address,
                latitude: coordinate?.latitude,
                longitude: coordinate?.longitude,
                placeId: placeId,
                featureId: featureId,
                featureKey: featureKey,
                sourceURL: urlString,
                note: note,
                tags: tags,
                categoryNames: categoryNames,
                source: .takeoutJSON,
                needsReview: linkIsAmbiguous || name == "Unnamed place"
            ))
        }
        return FileParseResult(places: places, issues: issues, rawRows: rawPlaces.count, skippedRows: skipped)
    }

    private static func geoJSONCoordinate(_ value: Any?) -> PlaceCoordinate? {
        guard let array = value as? [Any], array.count >= 2,
              let lng = doubleValue(array[0]), let lat = doubleValue(array[1]),
              PlaceCoordinate.isValid(latitude: lat, longitude: lng) else { return nil }
        return PlaceCoordinate(latitude: lat, longitude: lng)
    }

    private static func string(_ object: [String: Any], _ keys: [String]) -> String? {
        for key in keys {
            guard let value = object[key] else { continue }
            if let string = value as? String {
                let trimmed = string.trimmed
                if !trimmed.isEmpty { return trimmed }
            }
            if let number = value as? NSNumber, !(value is Bool) {
                return number.stringValue
            }
        }
        return nil
    }

    private static func doubleValue(_ value: Any?) -> Double? {
        if value is Bool { return nil }
        if let number = value as? NSNumber { return number.doubleValue }
        if let string = value as? String { return Double(string.trimmed) }
        return nil
    }

    private static func stringList(_ value: Any?) -> [String]? {
        guard let value else { return nil }
        if let array = value as? [Any] {
            let strings = array.compactMap { element -> String? in
                if let string = element as? String { return string.trimmed }
                if let number = element as? NSNumber { return number.stringValue }
                return nil
            }.filter { !$0.isEmpty }
            return strings.isEmpty ? nil : strings
        }
        if let string = value as? String {
            let trimmed = string.trimmed
            guard !trimmed.isEmpty else { return nil }
            // List names may contain commas, so semicolons and newlines are the safe separators here.
            let parts = trimmed.components(separatedBy: CharacterSet(charactersIn: ";\n")).map(\.trimmed).filter { !$0.isEmpty }
            return parts.isEmpty ? nil : parts
        }
        return nil
    }
}

/// Decodes the S2 cell encoded in the first half of a Google Maps feature ID
/// (`0x<cell>:0x<place>`) into coordinates. Current Google Takeout Saved CSVs omit
/// coordinates and addresses, but place links still carry this feature ID.
enum S2CellCoordinate {
    private static let maxLevel = 30
    private static let lookupBits = 4
    private static let swapMask = 0x01
    private static let invertMask = 0x02
    private static let posToIJ: [[Int]] = [
        [0, 1, 3, 2],
        [0, 2, 3, 1],
        [3, 2, 0, 1],
        [3, 1, 0, 2]
    ]
    private static let posToOrientation = [swapMask, 0, 0, invertMask | swapMask]

    private static let lookupIJ: [Int] = {
        var table = [Int](repeating: 0, count: 1 << (2 * lookupBits + 2))
        func fill(level: Int, i: Int, j: Int, originalOrientation: Int, pos: Int, orientation: Int) {
            if level == lookupBits {
                let ij = (i << lookupBits) + j
                table[(pos << 2) + originalOrientation] = (ij << 2) + orientation
                return
            }
            let nextLevel = level + 1
            let shiftedI = i << 1
            let shiftedJ = j << 1
            let shiftedPos = pos << 2
            let order = posToIJ[orientation]
            for index in 0..<4 {
                fill(
                    level: nextLevel,
                    i: shiftedI + (order[index] >> 1),
                    j: shiftedJ + (order[index] & 1),
                    originalOrientation: originalOrientation,
                    pos: shiftedPos + index,
                    orientation: orientation ^ posToOrientation[index]
                )
            }
        }
        for orientation in 0..<4 {
            fill(level: 0, i: 0, j: 0, originalOrientation: orientation, pos: 0, orientation: orientation)
        }
        return table
    }()

    static func coordinate(fromFeatureId featureId: String) -> PlaceCoordinate? {
        guard let rawCell = featureId.split(separator: ":").first else { return nil }
        var hex = String(rawCell).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if hex.hasPrefix("0x") { hex.removeFirst(2) }
        guard !hex.isEmpty, hex.count <= 16, let cellId = UInt64(hex, radix: 16) else { return nil }
        return coordinate(fromCellId: cellId)
    }

    static func coordinate(fromCellId cellId: UInt64) -> PlaceCoordinate? {
        guard cellId != 0 else { return nil }
        let face = Int(cellId >> 61)
        guard face < 6 else { return nil }
        let lsb = cellId & (0 &- cellId)
        guard lsb != 0, (lsb & 0x1555_5555_5555_5555) != 0 else { return nil }

        var i = 0
        var j = 0
        var bits = face & swapMask
        for k in stride(from: 7, through: 0, by: -1) {
            let width = k == 7 ? (maxLevel - 7 * lookupBits) : lookupBits
            let shift = k * 2 * lookupBits + 1
            let mask = (1 << (2 * width)) - 1
            bits += Int((cellId >> UInt64(shift)) & UInt64(mask)) << 2
            guard bits >= 0, bits < lookupIJ.count else { return nil }
            bits = lookupIJ[bits]
            i += (bits >> (lookupBits + 2)) << (k * lookupBits)
            j += ((bits >> 2) & ((1 << lookupBits) - 1)) << (k * lookupBits)
            bits &= (swapMask | invertMask)
        }

        let delta: Int
        if cellId & 1 != 0 {
            delta = 1
        } else if ((i ^ Int((cellId >> 2) & 1)) & 1) != 0 {
            delta = 2
        } else {
            delta = 0
        }
        let si = 2 * i + delta
        let ti = 2 * j + delta
        let scale = 0.5 / Double(1 << maxLevel)
        let u = stToUV(scale * Double(si))
        let v = stToUV(scale * Double(ti))
        let x: Double
        let y: Double
        let z: Double
        switch face {
        case 0: (x, y, z) = (1, u, v)
        case 1: (x, y, z) = (-u, 1, v)
        case 2: (x, y, z) = (-u, -v, 1)
        case 3: (x, y, z) = (-1, -v, -u)
        case 4: (x, y, z) = (v, -1, -u)
        default: (x, y, z) = (v, u, -1)
        }
        let latitude = atan2(z, sqrt(x * x + y * y)) * 180 / .pi
        let longitude = atan2(y, x) * 180 / .pi
        guard PlaceCoordinate.isValid(latitude: latitude, longitude: longitude) else { return nil }
        return PlaceCoordinate(latitude: latitude, longitude: longitude)
    }

    private static func stToUV(_ s: Double) -> Double {
        if s >= 0.5 {
            return (1.0 / 3.0) * (4 * s * s - 1)
        }
        return (1.0 / 3.0) * (1 - 4 * (1 - s) * (1 - s))
    }
}

/// RFC 4180-compatible CSV reader that keeps empty cells and supports embedded newlines and quotes.
enum CSV {
    static func parse(_ input: String) -> [[String]] {
        let text = input.hasPrefix("\u{FEFF}") ? String(input.dropFirst()) : input
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        let characters = Array(text)
        var index = 0

        func endField() {
            row.append(field)
            field = ""
        }
        func endRow() {
            endField()
            rows.append(row)
            row = []
        }

        while index < characters.count {
            let character = characters[index]
            if inQuotes {
                if character == "\"" {
                    if index + 1 < characters.count, characters[index + 1] == "\"" {
                        field.append("\"")
                        index += 2
                        continue
                    }
                    inQuotes = false
                } else {
                    field.append(character)
                }
            } else {
                switch character {
                case "\"":
                    if field.isEmpty {
                        inQuotes = true
                    } else {
                        field.append(character)
                    }
                case ",":
                    endField()
                case "\r\n", "\r", "\n":
                    // Swift treats a CRLF pair as one extended grapheme cluster, so match it explicitly.
                    endRow()
                default:
                    field.append(character)
                }
            }
            index += 1
        }
        if !field.isEmpty || !row.isEmpty || inQuotes {
            endRow()
        }
        return rows
    }
}
