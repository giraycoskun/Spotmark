import SwiftUI
import UniformTypeIdentifiers

struct ImportPreviewPayload: Identifiable {
    let id = UUID()
    let batch: ImportBatch
}

struct ImportView: View {
    @EnvironmentObject private var store: SpotmarkStore

    @State private var showFileImporter = false
    @State private var preview: ImportPreviewPayload?
    @State private var lastSummary: ImportSummary?
    @State private var lastImportLabel: String?
    @State private var errorMessage: String?

    private var importerTypes: [UTType] {
        var types: [UTType] = [.commaSeparatedText, .json, .plainText, .data]
        if let csv = UTType(filenameExtension: "csv"), !types.contains(csv) {
            types.insert(csv, at: 0)
        }
        return types
    }

    var body: some View {
        NavigationStack {
            ZStack {
                SpotmarkTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        if let lastSummary {
                            lastImportCard(lastSummary)
                        }
                        howItWorksCard
                        actionsCard
                        privacyCard
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 32)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: importerTypes,
                allowsMultipleSelection: true
            ) { result in
                handleFileSelection(result)
            }
            .sheet(item: $preview) { payload in
                ImportPreviewView(batch: payload.batch) { summary, label in
                    lastSummary = summary
                    lastImportLabel = label
                }
                .environmentObject(store)
            }
            .alert("Import", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Import")
                .font(.system(size: 29, weight: .bold, design: .rounded))
                .foregroundStyle(SpotmarkTheme.ink)
            Text("Bring your Google Takeout lists into Spotmark.")
                .font(.subheadline)
                .foregroundStyle(SpotmarkTheme.secondaryInk)
        }
    }

    private func lastImportCard(_ summary: ImportSummary) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: "checkmark.circle.fill")
                .font(.title3)
                .foregroundStyle(SpotmarkTheme.teal)
            VStack(alignment: .leading, spacing: 3) {
                Text("Last import complete")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(SpotmarkTheme.ink)
                Text("Added \(summary.added) \(summary.added == 1 ? "place" : "places") · Updated \(summary.merged) existing \(summary.merged == 1 ? "place" : "places")")
                    .font(.footnote)
                    .foregroundStyle(SpotmarkTheme.secondaryInk)
                    .accessibilityIdentifier("import.lastSummary")
                if let lastImportLabel {
                    Text(lastImportLabel)
                        .font(.caption2)
                        .foregroundStyle(SpotmarkTheme.secondaryInk)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(SpotmarkTheme.tealSoft.opacity(0.75))
        )
    }

    private var howItWorksCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            SpotmarkSectionLabel(text: "How it works")
            stepRow(
                number: "1",
                title: "Export from Google Takeout",
                detail: "At takeout.google.com choose Saved for one CSV per list, and/or Maps (your places) for Saved Places.json."
            )
            stepRow(
                number: "2",
                title: "Unzip, then choose files",
                detail: "Keep the CSV and JSON files together or pick a single list. List names come from CSV filenames; notes, tags and comments are kept."
            )
            stepRow(
                number: "3",
                title: "Review before importing",
                detail: "Spotmark previews what it found, merges duplicates by Place ID, Maps reference or URL, and keeps rows with missing details for you to edit."
            )
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .spotmarkCard(cornerRadius: 20)
    }

    private func stepRow(number: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number)
                .font(.caption.weight(.bold))
                .foregroundStyle(SpotmarkTheme.accent)
                .frame(width: 26, height: 26)
                .background(Circle().fill(SpotmarkTheme.accentSoft))
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(SpotmarkTheme.ink)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(SpotmarkTheme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var actionsCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            Button {
                showFileImporter = true
            } label: {
                Label("Choose Takeout files", systemImage: "folder")
            }
            .buttonStyle(SpotmarkPrimaryButtonStyle())
            .accessibilityIdentifier("import.chooseFiles")

            Text("Accepts Saved list CSVs (Title, Note, URL, Tags, Comment, including localized headers) and Saved Places.json GeoJSON. You can select several files at once.")
                .font(.caption)
                .foregroundStyle(SpotmarkTheme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)

            Divider().overlay(SpotmarkTheme.hairline)

            Button {
                loadSamples()
            } label: {
                Label("Preview synthetic sample library", systemImage: "sparkles")
            }
            .buttonStyle(SpotmarkSecondaryButtonStyle())
            .accessibilityIdentifier("import.samples")

            Text("Uses the bundled synthetic fixtures: 12 rows across two lists and one GeoJSON export become 8 unique places, with duplicates merged.")
                .font(.caption)
                .foregroundStyle(SpotmarkTheme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .spotmarkCard(cornerRadius: 20)
    }

    private var privacyCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lock.shield")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(SpotmarkTheme.teal)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text("Local-first and honest about limits")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(SpotmarkTheme.ink)
                Text("Imported files are read on this device and never uploaded. Spotmark does not sign in to Google, scrape private lists, or sync changes back to Google Saved Lists. Re-import a fresh Takeout file to bring in newer additions.")
                    .font(.footnote)
                    .foregroundStyle(SpotmarkTheme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(SpotmarkTheme.tealSoft.opacity(0.5))
        )
    }

    private func loadSamples() {
        let files = SampleLibrary.bundledFiles()
        let batch = TakeoutImporter.buildBatch(files: files, sourceOverride: .sample)
        guard !batch.places.isEmpty else {
            errorMessage = "The synthetic sample files are missing from this build."
            return
        }
        preview = ImportPreviewPayload(batch: batch)
    }

    private func handleFileSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            if (error as NSError).code == NSUserCancelledError { return }
            errorMessage = "Could not open the file picker: \(error.localizedDescription)"
        case .success(let urls):
            var files: [ImportFile] = []
            var unreadable = 0
            for url in urls {
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    files.append(ImportFile(name: url.lastPathComponent, data: data))
                } else {
                    unreadable += 1
                }
            }
            guard !files.isEmpty else {
                errorMessage = "Spotmark could not read the selected file(s). Copy them into Files and try again."
                return
            }
            var batch = TakeoutImporter.buildBatch(files: files)
            if unreadable > 0 {
                batch.issues.append("Could not read \(unreadable) selected \(unreadable == 1 ? "file" : "files").")
            }
            guard !batch.places.isEmpty else {
                errorMessage = batch.issues.first ?? "No places were found in the selected files. Choose a Takeout Saved CSV or Saved Places.json."
                return
            }
            preview = ImportPreviewPayload(batch: batch)
        }
    }
}
