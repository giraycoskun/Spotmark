import Foundation

enum LinkKind: String, Sendable {
    case place
    case ambiguous
    case notMaps
    case error
}

struct ParsedPlaceLink: Equatable, Sendable {
    var kind: LinkKind
    var name: String?
    var city: String? = nil
    var address: String?
    var latitude: Double?
    var longitude: Double?
    var placeId: String?
    var featureId: String?
    var featureKey: String?
    var sourceURL: String?
    var resolvedURL: String?
    var message: String?
    var isShortLink: Bool

    var coordinate: PlaceCoordinate? {
        guard let latitude, let longitude,
              PlaceCoordinate.isValid(latitude: latitude, longitude: longitude) else { return nil }
        return PlaceCoordinate(latitude: latitude, longitude: longitude)
    }

    static func failure(kind: LinkKind, message: String, sourceURL: String? = nil, isShortLink: Bool = false) -> ParsedPlaceLink {
        ParsedPlaceLink(
            kind: kind, name: nil, address: nil, latitude: nil, longitude: nil,
            placeId: nil, featureId: nil, featureKey: nil, sourceURL: sourceURL,
            resolvedURL: nil, message: message, isShortLink: isShortLink
        )
    }
}

enum MapsLinkParser {
    private static let googleHostPattern = #"^(?:(?:www|maps)\.)?google\.(?:[a-z]{2,3}|co\.[a-z]{2}|com\.[a-z]{2})$"#

    static func extractURL(from text: String) -> String? {
        let trimmed = text.trimmed
        // Apostrophes are valid inside URLs (for example "Molly Malone's"), so only quotes and
        // angle brackets stop a URL. Trailing sentence punctuation is stripped separately.
        if let withScheme = firstMatch(#"https?://[^\s<>"]+"#, in: trimmed, group: 0) {
            return cleanExtractedURL(withScheme)
        }
        if let short = firstMatch(#"(?:maps\.app\.goo\.gl|goo\.gl/maps)/[^\s<>"]+"#, in: trimmed, group: 0, caseInsensitive: true) {
            return cleanExtractedURL("https://\(short)")
        }
        if let long = firstMatch(#"(?:(?:www|maps)\.)?google\.[a-z.]+/maps[^\s<>"]*"#, in: trimmed, group: 0, caseInsensitive: true) {
            return cleanExtractedURL("https://\(long)")
        }
        return nil
    }

    private static func cleanExtractedURL(_ value: String) -> String {
        var result = value
        let trailing = CharacterSet(charactersIn: ".,;:!?)]}\"'")
        while let last = result.unicodeScalars.last, trailing.contains(last) {
            result.removeLast()
        }
        return result
    }

    static func canonicalShortLink(_ url: URL) -> URL? {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host?.lowercased() else { return nil }
        let segments = url.pathComponents.filter { $0 != "/" }
        let codeAllowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-")
        if host == "maps.app.goo.gl", segments.count == 1,
           !segments[0].isEmpty, segments[0].unicodeScalars.allSatisfy({ codeAllowed.contains($0) }) {
            return URL(string: "https://maps.app.goo.gl/\(segments[0])")
        }
        if host == "goo.gl", segments.count == 2, segments[0].lowercased() == "maps",
           !segments[1].isEmpty, segments[1].unicodeScalars.allSatisfy({ codeAllowed.contains($0) }) {
            return URL(string: "https://goo.gl/maps/\(segments[1])")
        }
        return nil
    }

    static func isShortLink(_ url: URL) -> Bool {
        let host = url.host?.lowercased() ?? ""
        return host == "maps.app.goo.gl" || (host == "goo.gl" && url.path.lowercased().hasPrefix("/maps"))
    }

    static func isGoogleMapsHost(_ url: URL) -> Bool {
        let host = url.host?.lowercased() ?? ""
        if host == "maps.app.goo.gl" || host == "goo.gl" { return true }
        return firstMatch(googleHostPattern, in: host, group: 0) != nil
    }

    static func isAllowedGoogleHost(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return false }
        return isGoogleMapsHost(url)
    }

    static func featureKey(fromFeatureId featureId: String) -> String? {
        guard let colon = featureId.lastIndex(of: ":") else { return nil }
        var suffix = String(featureId[featureId.index(after: colon)...]).lowercased()
        if suffix.hasPrefix("0x") { suffix.removeFirst(2) }
        return suffix.isEmpty ? nil : suffix
    }

    static func featureKey(fromCID cid: String) -> String? {
        let trimmed = cid.trimmed.lowercased()
        guard !trimmed.isEmpty else { return nil }
        if trimmed.contains(":") { return featureKey(fromFeatureId: trimmed) }
        if trimmed.hasPrefix("0x") {
            let suffix = String(trimmed.dropFirst(2))
            return suffix.isEmpty ? nil : suffix
        }
        if let decimal = UInt64(trimmed) {
            return String(decimal, radix: 16)
        }
        return nil
    }

    static func parse(_ rawInput: String) -> ParsedPlaceLink {
        let raw = rawInput.trimmed
        let looksLikeDirectURL = raw.lowercased().hasPrefix("http://") || raw.lowercased().hasPrefix("https://")
        let extracted = looksLikeDirectURL ? raw : (extractURL(from: raw) ?? raw)
        let normalized = normalizeURLString(extracted)
        guard let url = URL(string: normalized), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return .failure(kind: .error, message: "That does not look like a web link.")
        }
        if isShortLink(url) {
            let source = canonicalShortLink(url)?.absoluteString ?? normalized
            return .failure(
                kind: .ambiguous,
                message: "This short link needs to be resolved before it can be saved.",
                sourceURL: source,
                isShortLink: true
            )
        }
        guard isGoogleMapsHost(url) else {
            return .failure(kind: .notMaps, message: "This is not a Google Maps link.")
        }
        return parseResolved(url: url, sourceURL: normalized, resolvedURL: nil)
    }

    static func parseResolved(url: URL, sourceURL: String, resolvedURL: String?) -> ParsedPlaceLink {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return .failure(kind: .error, message: "The Google Maps link could not be read.")
        }
        let rawPath = components.percentEncodedPath
        let path = decodeMapsComponent(rawPath)
        let lowerPath = path.lowercased()
        let absoluteEncoded = url.absoluteString
        let items = components.queryItems ?? []

        func queryValue(_ names: [String]) -> String? {
            for name in names {
                if let item = items.first(where: { $0.name.lowercased() == name }), let value = item.value {
                    let trimmed = value.trimmed
                    if !trimmed.isEmpty { return trimmed }
                }
            }
            return nil
        }

        let queryText = queryValue(["q", "query"])
        let llText = queryValue(["ll"])
        let ftid = queryValue(["ftid"]) ?? firstMatch(#"!1s(0x[0-9a-fA-F]+:0x[0-9a-fA-F]+)"#, in: absoluteEncoded)
        let explicitPlaceId = queryValue(["place_id", "query_place_id", "placeid"])
        let regexPlaceId = firstMatch(#"(?:place_id:|!1s)(ChI[A-Za-z0-9_-]{8,})"#, in: absoluteEncoded)
        let cid = queryValue(["cid"])

        func failure(_ kind: LinkKind, _ message: String) -> ParsedPlaceLink {
            ParsedPlaceLink(
                kind: kind, name: nil, address: nil, latitude: nil, longitude: nil,
                placeId: nil, featureId: nil, featureKey: nil,
                sourceURL: sourceURL, resolvedURL: resolvedURL, message: message, isShortLink: false
            )
        }

        // Short links and Google account content are handled before looking at paths.
        if isShortLink(url) {
            return failure(.ambiguous, "This short link needs to be resolved before it can be saved.")
        }
        if lowerPath.hasPrefix("/maps/contrib") || lowerPath.hasPrefix("/maps/placelists") || lowerPath.contains("/placelists/") {
            return failure(.ambiguous, "This link opens a list or contribution page, not one place. Add a place manually instead of guessing.")
        }
        if lowerPath.hasPrefix("/maps/dir") {
            return failure(.ambiguous, "Directions links cover more than one place. Add a place manually instead of guessing.")
        }

        var pathName: String?
        var pathCoordinates: PlaceCoordinate?
        var pathPlaceId: String?
        var searchTail: String?
        var pathClaimsSinglePlace = false
        var isPlacePath = false

        if let placeRegex = try? NSRegularExpression(pattern: #"/maps/place/([^/]+)"#, options: [.caseInsensitive]) {
            let nsPath = rawPath as NSString
            // Decode only the captured segment so a plus sign stands for a space as Google writes it.
            if let match = placeRegex.firstMatch(in: path, range: NSRange(location: 0, length: (path as NSString).length)),
               match.numberOfRanges > 1 {
                let segmentRaw = (path as NSString).substring(with: match.range(at: 1))
                let segment = segmentRaw.trimmed
                isPlacePath = true
                pathClaimsSinglePlace = true
                if let coords = PlaceCoordinate.parseLatLng(segment.replacingOccurrences(of: "+", with: " ")) {
                    pathCoordinates = coords
                    pathName = "Dropped pin"
                } else if segment.hasPrefix("ChI") && !segment.contains(" ") {
                    pathPlaceId = segment
                } else if !segment.isEmpty {
                    pathName = segment.replacingOccurrences(of: "+", with: " ").trimmed
                }
            }
            _ = nsPath
        }

        if lowerPath.hasPrefix("/maps/search") {
            let tail = String(path.dropFirst("/maps/search".count)).trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
            if !tail.isEmpty {
                let cleanedTail = decodeQueryText(tail)
                if let coords = PlaceCoordinate.parseLatLng(cleanedTail) {
                    pathCoordinates = coords
                    pathName = "Dropped pin"
                    pathClaimsSinglePlace = true
                } else {
                    searchTail = cleanedTail
                }
            }
        }

        let decodedQueryName = queryText.map(decodeQueryText)
        let decodedLL = llText.map(decodeQueryText)
        let explicitQueryPlaceId = explicitPlaceId ?? queryValue(["query_place_id"]) ?? regexPlaceId ?? pathPlaceId
        let hasUniqueReference = explicitQueryPlaceId != nil || ftid != nil || cid != nil

        // Coordinates: an explicit place pin (!3d!4d) beats the camera position, which beats a dropped-pin query.
        var coordinate = pathCoordinates
        if coordinate == nil {
            coordinate = pinCoordinates(in: absoluteEncoded)
        }
        if coordinate == nil, let decodedQueryName, let parsed = PlaceCoordinate.parseLatLng(decodedQueryName) {
            coordinate = parsed
        }
        if coordinate == nil, let decodedQueryName, let parsed = PlaceCoordinate.parseLatLng(decodedQueryName.replacingOccurrences(of: "loc:", with: "")) {
            coordinate = parsed
        }
        if coordinate == nil, let decodedLL, let parsed = PlaceCoordinate.parseLatLng(decodedLL) {
            coordinate = parsed
        }
        if coordinate == nil {
            coordinate = cameraCoordinates(in: rawPath)
        }

        var name: String?
        var address: String?
        var placeholderMessage: String?

        if isPlacePath {
            name = pathName
        } else if lowerPath.hasPrefix("/maps/search") {
            if let searchTail, !searchTail.isEmpty {
                if hasUniqueReference {
                    name = searchTail
                } else {
                    return failure(.ambiguous, "This is a Google Maps search, not one place. Add a place manually instead of guessing.")
                }
            } else if let decodedQueryName, PlaceCoordinate.parseLatLng(decodedQueryName) == nil, !decodedQueryName.isEmpty {
                if hasUniqueReference {
                    name = decodedQueryName
                } else {
                    return failure(.ambiguous, "This is a Google Maps search, not one place. Add a place manually instead of guessing.")
                }
            } else if coordinate != nil {
                name = "Dropped pin"
            } else {
                return failure(.ambiguous, "This Google Maps search does not identify one place.")
            }
        } else if lowerPath.hasPrefix("/maps/@") {
            guard hasUniqueReference || coordinate != nil else {
                return failure(.ambiguous, "This link is a map view, not one place. Add a place manually instead of guessing.")
            }
            if let decodedQueryName, PlaceCoordinate.parseLatLng(decodedQueryName) == nil, !decodedQueryName.isEmpty {
                name = decodedQueryName
            } else if coordinate != nil, ftid == nil && cid == nil && explicitQueryPlaceId == nil {
                name = "Dropped pin"
            }
        } else if lowerPath.hasPrefix("/maps") || lowerPath.isEmpty || lowerPath == "/" {
            if let decodedQueryName, PlaceCoordinate.parseLatLng(decodedQueryName) == nil {
                if hasUniqueReference {
                    name = decodedQueryName
                    address = decodedQueryName
                } else {
                    return failure(.ambiguous, "This Google Maps link is a search, not one place. Add a place manually instead of guessing.")
                }
            } else if coordinate != nil {
                name = "Dropped pin"
            } else if ftid != nil || cid != nil || explicitQueryPlaceId != nil {
                name = nil
            } else {
                return failure(.ambiguous, "This Google Maps link does not identify one place. Add a place manually instead of guessing.")
            }
        } else {
            return failure(.notMaps, "This is not a Google Maps place link.")
        }

        if isPlacePath, name == nil, let decodedQueryName, PlaceCoordinate.parseLatLng(decodedQueryName) == nil, !decodedQueryName.isEmpty {
            // Some share links put the readable name in `q` while keeping `/maps/place/` and an ftid.
            if hasUniqueReference {
                name = decodedQueryName
                address = decodedQueryName
            }
        }

        let featureId = ftid?.lowercased()
        let featureKey = featureKey(fromFeatureId: ftid ?? "") ?? featureKey(fromCID: cid ?? "")
        let placeId = explicitQueryPlaceId?.trimmed.isEmpty == false ? explicitQueryPlaceId : nil

        if name == nil && pathPlaceId == nil && placeId == nil && !hasUniqueReference && coordinate == nil {
            return failure(.ambiguous, "This link does not contain a place name, coordinates, or Place ID.")
        }
        if name == nil {
            placeholderMessage = "Google Maps did not include a place name in this link. Add one before saving."
        }

        let resolved = resolvedURL ?? url.absoluteString
        return ParsedPlaceLink(
            kind: .place,
            name: name,
            address: address,
            latitude: coordinate?.latitude,
            longitude: coordinate?.longitude,
            placeId: placeId,
            featureId: featureId,
            featureKey: featureKey,
            sourceURL: sourceURL,
            resolvedURL: resolved == sourceURL ? nil : resolved,
            message: placeholderMessage,
            isShortLink: isShortLink(URL(string: sourceURL) ?? url)
        )
    }

    private static func normalizeURLString(_ raw: String) -> String {
        var value = raw.trimmed
        let lower = value.lowercased()
        if !lower.hasPrefix("http://") && !lower.hasPrefix("https://") {
            value = "https://\(value)"
        }
        return value
    }

    private static func decodeMapsComponent(_ encoded: String) -> String {
        let withSpaces = encoded.replacingOccurrences(of: "+", with: " ")
        return (withSpaces.removingPercentEncoding ?? withSpaces).trimmed
    }

    private static func decodeQueryText(_ value: String) -> String {
        let decoded = value.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? value.replacingOccurrences(of: "+", with: " ")
        return decoded.trimmed
    }

    private static func pinCoordinates(in encoded: String) -> PlaceCoordinate? {
        guard let latText = firstMatch(#"!3d(-?\d{1,3}(?:\.\d+)?)"#, in: encoded),
              let lngText = firstMatch(#"!4d(-?\d{1,3}(?:\.\d+)?)"#, in: encoded),
              let lat = Double(latText), let lng = Double(lngText),
              PlaceCoordinate.isValid(latitude: lat, longitude: lng) else { return nil }
        return PlaceCoordinate(latitude: lat, longitude: lng)
    }

    private static func cameraCoordinates(in encodedPath: String) -> PlaceCoordinate? {
        guard let latText = firstMatch(#"@(-?\d{1,3}(?:\.\d+)?),(-?\d{1,3}(?:\.\d+)?)"#, in: encodedPath),
              let lngText = firstMatch(#"@-?\d{1,3}(?:\.\d+)?,(-?\d{1,3}(?:\.\d+)?)"#, in: encodedPath),
              let lat = Double(latText), let lng = Double(lngText),
              PlaceCoordinate.isValid(latitude: lat, longitude: lng) else { return nil }
        return PlaceCoordinate(latitude: lat, longitude: lng)
    }

    static func firstMatch(_ pattern: String, in text: String, group: Int = 1, caseInsensitive: Bool = true) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: caseInsensitive ? [.caseInsensitive] : []) else {
            return nil
        }
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        guard let match = regex.firstMatch(in: text, range: range),
              match.numberOfRanges > group else { return nil }
        let resultRange = match.range(at: group)
        guard resultRange.location != NSNotFound else { return nil }
        return ns.substring(with: resultRange)
    }
}

enum ShortLinkError: LocalizedError, Equatable {
    case blockedHost
    case tooManyRedirects
    case expired(Int)
    case server(Int)
    case noLocation
    case didNotResolve
    case network(String)

    var errorDescription: String? {
        switch self {
        case .blockedHost: return "The short link redirected outside Google Maps, so Spotmark stopped."
        case .tooManyRedirects: return "The short link redirected too many times."
        case .expired(let code): return "This short link is no longer active (HTTP \(code))."
        case .server(let code): return "Google Maps returned HTTP \(code) for this link."
        case .noLocation: return "The short link did not point to a Google Maps page."
        case .didNotResolve: return "This short link did not expand to a Google Maps place."
        case .network: return "Could not reach the short-link service. Check your connection or add the place manually."
        }
    }
}

enum MapsLinkResolver {
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 15
        configuration.httpShouldSetCookies = false
        return URLSession(configuration: configuration)
    }()

    /// Follows public `maps.app.goo.gl` / `goo.gl/maps` links and then parses the final Google Maps URL.
    static func resolve(text: String) async -> ParsedPlaceLink {
        guard let extracted = MapsLinkParser.extractURL(from: text) else {
            return .failure(kind: .notMaps, message: "No Google Maps link was found in the shared text. Add a name to save it manually.")
        }
        let normalized = extracted.trimmed
        guard let url = URL(string: normalized), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return .failure(kind: .error, message: "That does not look like a web link.")
        }
        guard let canonicalShort = MapsLinkParser.canonicalShortLink(url) else {
            return MapsLinkParser.parse(normalized)
        }
        let source = canonicalShort.absoluteString
        do {
            let finalURL = try await followShortLink(canonicalShort)
            let finalString = finalURL.absoluteString
            let parsed = MapsLinkParser.parseResolved(url: finalURL, sourceURL: source, resolvedURL: finalString)
            return parsed
        } catch let error as ShortLinkError {
            let message = error.errorDescription ?? "The short link could not be resolved."
            return .failure(kind: .error, message: message, sourceURL: source, isShortLink: true)
        } catch {
            return .failure(kind: .error, message: ShortLinkError.network(error.localizedDescription).errorDescription ?? "The short link could not be resolved.", sourceURL: source, isShortLink: true)
        }
    }

    private static func followShortLink(_ start: URL) async throws -> URL {
        let delegate = NoRedirectDelegate()
        var current = start
        var hops = 0
        while hops < 8 {
            hops += 1
            guard MapsLinkParser.isAllowedGoogleHost(current) else { throw ShortLinkError.blockedHost }
            if current.host?.lowercased() == "consent.google.com" {
                guard let next = consentContinueURL(from: current) else { throw ShortLinkError.blockedHost }
                current = next
                continue
            }
            var request = URLRequest(url: current)
            request.httpMethod = "GET"
            request.timeoutInterval = 10
            request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
            request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")

            let response: URLResponse
            do {
                (_, response) = try await session.data(for: request, delegate: delegate)
            } catch {
                throw ShortLinkError.network(error.localizedDescription)
            }
            guard let http = response as? HTTPURLResponse else { throw ShortLinkError.didNotResolve }
            let status = http.statusCode
            switch status {
            case 300...399:
                guard let location = http.value(forHTTPHeaderField: "Location"), !location.isEmpty else {
                    throw ShortLinkError.noLocation
                }
                guard let next = URL(string: location, relativeTo: current)?.absoluteURL else {
                    throw ShortLinkError.noLocation
                }
                if next.host?.lowercased() == "consent.google.com" {
                    guard let continueURL = consentContinueURL(from: next) else { throw ShortLinkError.blockedHost }
                    current = continueURL
                } else {
                    current = next
                }
            case 200...299:
                guard !MapsLinkParser.isShortLink(current),
                      MapsLinkParser.isGoogleMapsHost(current) else {
                    throw ShortLinkError.didNotResolve
                }
                return current
            case 404, 410:
                throw ShortLinkError.expired(status)
            default:
                throw ShortLinkError.server(status)
            }
        }
        throw ShortLinkError.tooManyRedirects
    }

    private static func consentContinueURL(from url: URL) -> URL? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let value = components.queryItems?.first(where: { $0.name == "continue" })?.value,
              let target = URL(string: value),
              MapsLinkParser.isAllowedGoogleHost(target) else { return nil }
        return target
    }
}

private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
