import Foundation

enum SampleLibrary {
    /// Loads the synthetic Takeout sample set shipped with the app. Edge-case fixtures stay out of
    /// the one-tap sample library so the default demo matches the README's 12-rows-to-8-places story.
    static func bundledFiles(bundle: Bundle = .main, includeEdgeCases: Bool = false) -> [ImportFile] {
        for name in ["TakeoutSamples", "takeout"] {
            if let root = bundle.url(forResource: name, withExtension: nil) {
                let files = files(in: root, includeEdgeCases: includeEdgeCases)
                if !files.isEmpty { return files }
            }
        }
        return []
    }

    static func files(in root: URL, includeEdgeCases: Bool = false) -> [ImportFile] {
        let fileManager = FileManager.default
        guard let enumerator = fileManager.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var collected: [(path: String, file: ImportFile)] = []
        let rootPath = root.standardizedFileURL.path
        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey]), values.isRegularFile == true else {
                continue
            }
            let ext = url.pathExtension.lowercased()
            guard ext == "csv" || ext == "json" else { continue }
            let relative = String(url.standardizedFileURL.path.dropFirst(rootPath.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if !includeEdgeCases && relative.localizedCaseInsensitiveContains("Edge cases") { continue }
            guard let file = ImportFile(url: url) else { continue }
            collected.append((relative, file))
        }
        collected.sort { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        return collected.map(\.file)
    }
}
