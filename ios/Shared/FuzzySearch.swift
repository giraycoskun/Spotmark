import Foundation

/// Local, deterministic fuzzy search. Every query token must match the place; better field
/// matches rank higher. Typo tolerance is one edit for short words and two for long words.
enum FuzzySearch {
    struct Hit: Equatable {
        let place: Place
        let score: Double
    }

    private struct WeightedField {
        let text: String
        let weight: Double
    }

    static func rank(places: [Place], categories: [Category], query: String) -> [Place] {
        search(places: places, categories: categories, query: query).map(\.place)
    }

    static func search(places: [Place], categories: [Category], query: String) -> [Hit] {
        let tokens = TextNormalizer.tokens(query)
        guard !tokens.isEmpty else {
            return places
                .sorted { $0.createdAt > $1.createdAt }
                .map { Hit(place: $0, score: 0) }
        }

        var hits: [Hit] = []
        for place in places {
            let fields = fields(for: place, categories: categories)
            var total = 0.0
            var allTokensMatched = true
            for token in tokens {
                var best = 0.0
                for field in fields {
                    let local = fieldScore(token: token, field: field.text)
                    if local > 0 { best = max(best, local * field.weight) }
                }
                if best == 0 {
                    allTokensMatched = false
                    break
                }
                total += best
            }
            if allTokensMatched {
                hits.append(Hit(place: place, score: total / Double(tokens.count)))
            }
        }

        return hits.sorted { lhs, rhs in
            if abs(lhs.score - rhs.score) > 0.000_001 { return lhs.score > rhs.score }
            let leftName = TextNormalizer.phrase(lhs.place.name)
            let rightName = TextNormalizer.phrase(rhs.place.name)
            if leftName != rightName { return leftName < rightName }
            return lhs.place.updatedAt > rhs.place.updatedAt
        }
    }

    private static func fields(for place: Place, categories: [Category]) -> [WeightedField] {
        let categoryNames = place.categoryIds.compactMap { id in categories.first { $0.id == id }?.name }
        var fields: [WeightedField] = [
            WeightedField(text: place.name, weight: 4.0),
            WeightedField(text: place.city, weight: 2.6),
            WeightedField(text: place.address, weight: 1.5),
            WeightedField(text: place.tags.joined(separator: " "), weight: 3.0),
            WeightedField(text: categoryNames.joined(separator: " "), weight: 2.2),
            WeightedField(text: place.note, weight: 1.6),
            WeightedField(text: place.importedNote, weight: 1.2)
        ]
        if !place.placeId.isEmpty { fields.append(WeightedField(text: place.placeId, weight: 0.9)) }
        if !place.featureId.isEmpty { fields.append(WeightedField(text: place.featureId, weight: 0.5)) }
        return fields
    }

    /// Scores one folded token against one field. Zero means the token does not match.
    static func fieldScore(token: String, field rawField: String) -> Double {
        let text = TextNormalizer.phrase(rawField)
        guard !token.isEmpty, !text.isEmpty else { return 0 }
        let words = text.split(separator: " ").map(String.init)

        if text == token { return 1.5 }
        if words.contains(token) { return 1.4 }
        if text.hasPrefix(token) { return 1.25 }
        if words.contains(where: { $0.hasPrefix(token) }) { return 1.2 }
        if text.contains(token) { return 1.0 }

        guard token.count >= 4 else { return 0 }
        let maxDistance = token.count >= 7 ? 2 : 1
        var bestDistance = Int.max
        for word in words where abs(word.count - token.count) <= maxDistance {
            bestDistance = min(bestDistance, damerauLevenshtein(token, word))
        }
        if bestDistance <= maxDistance {
            return 0.95 - Double(bestDistance) / Double(token.count + 1)
        }

        if let density = subsequenceDensity(token: token, in: text), density >= 0.65 {
            return 0.55 + 0.2 * density
        }
        return 0
    }

    static func damerauLevenshtein(_ lhs: String, _ rhs: String) -> Int {
        let a = Array(lhs)
        let b = Array(rhs)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var dp = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in 0...a.count { dp[i][0] = i }
        for j in 0...b.count { dp[0][j] = j }
        for i in 1...a.count {
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                var value = min(dp[i - 1][j] + 1, dp[i][j - 1] + 1, dp[i - 1][j - 1] + cost)
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] {
                    value = min(value, dp[i - 2][j - 2] + 1)
                }
                dp[i][j] = value
            }
        }
        return dp[a.count][b.count]
    }

    /// Returns how tightly the token's characters appear as a subsequence of the field (0...1).
    static func subsequenceDensity(token: String, in text: String) -> Double? {
        let needle = Array(token)
        let haystack = Array(text)
        guard !needle.isEmpty, !haystack.isEmpty else { return nil }
        var positions: [Int] = []
        var needleIndex = 0
        for (index, character) in haystack.enumerated() {
            if character == needle[needleIndex] {
                positions.append(index)
                needleIndex += 1
                if needleIndex == needle.count { break }
            }
        }
        guard needleIndex == needle.count, let first = positions.first, let last = positions.last else { return nil }
        let span = last - first + 1
        return Double(needle.count) / Double(span)
    }
}
