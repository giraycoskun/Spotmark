import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ImportPreviewPayload: Identifiable {
    let id = UUID()
    let batch: ImportBatch
}

private enum ImportSheet: Identifiable {
    case picker
    case preview(ImportPreviewPayload)

    var id: String {
        switch self {
        case .picker: return "picker"
        case .preview(let payload): return payload.id.uuidString
        }
    }
}

private enum ImportHost {
    /// LiveContainer runs guest apps in its own process and exposes LC_HOME_PATH.
    /// Its sandbox can stall SwiftUI's open-in-place importer on Open, so guests use
    /// a UIKit picker that requests copies into the app's container instead.
    static var isLiveContainerGuest: Bool {
        getenv("LC_HOME_PATH") != nil
    }
}

private struct ImportDocumentPicker: UIViewControllerRepresentable {
    let types: [UTType]
    let onFinish: ([URL]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.allowsMultipleSelection = true
        picker.delegate = context.coordinator
        picker.modalPresentationStyle = .pageSheet
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {
        context.coordinator.onFinish = onFinish
        controller.allowsMultipleSelection = true
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        var onFinish: ([URL]) -> Void

        init(onFinish: @escaping ([URL]) -> Void) {
            self.onFinish = onFinish
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onFinish(urls)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onFinish([])
        }
    }
}

struct ImportView: View {
    @EnvironmentObject private var store: SpotmarkStore

    @State private var showFileImporter = false
    @State private var activeSheet: ImportSheet?
    @State private var pendingPickerURLs: [URL] = []
    @State private var pickerSheetVisible = false
    @State private var isLoadingFiles = false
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
            .sheet(item: $activeSheet) { sheet in
                switch sheet {
                case .picker:
                    ImportDocumentPicker(types: importerTypes) { urls in
                        handlePickerFinished(urls)
                    }
                    .onAppear { pickerSheetVisible = true }
                    .onDisappear {
                        pickerSheetVisible = false
                        schedulePickerDelivery()
                    }
                case .preview(let payload):
                    ImportPreviewView(batch: payload.batch) { summary, label in
                        lastSummary = summary
                        lastImportLabel = label
                    }
                    .environmentObject(store)
                }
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
                presentPicker()
            } label: {
                Label("Choose Takeout files", systemImage: "folder")
            }
            .buttonStyle(SpotmarkPrimaryButtonStyle())
            .disabled(isLoadingFiles)
            .accessibilityIdentifier("import.chooseFiles")

            if isLoadingFiles {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Reading selected files…")
                        .font(.caption)
                        .foregroundStyle(SpotmarkTheme.secondaryInk)
                }
                .accessibilityIdentifier("import.readingFiles")
            }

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
        activeSheet = .preview(ImportPreviewPayload(batch: batch))
    }

    private func presentPicker() {
        guard !isLoadingFiles else { return }
        if ImportHost.isLiveContainerGuest {
            activeSheet = .picker
        } else {
            showFileImporter = true
        }
    }

    /// The picker sheet can dismiss just before UIDocumentPickerDelegate reports the
    /// selection (or just after it), so deliver the pending URLs whenever the sheet is
    /// gone. The short fallback covers hosts that never send the disappear callback.
    private func handlePickerFinished(_ urls: [URL]) {
        pendingPickerURLs = urls
        activeSheet = nil
        if pickerSheetVisible {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                deliverPendingPickerSelection()
            }
        } else {
            schedulePickerDelivery()
        }
    }

    private func schedulePickerDelivery() {
        DispatchQueue.main.async {
            deliverPendingPickerSelection()
        }
    }

    private func deliverPendingPickerSelection() {
        guard !pendingPickerURLs.isEmpty else { return }
        let urls = pendingPickerURLs
        pendingPickerURLs = []
        handleFileSelection(.success(urls))
    }

    private func handleFileSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            if (error as NSError).code == NSUserCancelledError { return }
            errorMessage = "Could not open the file picker: \(error.localizedDescription)"
        case .success(let urls):
            guard !urls.isEmpty else {
                errorMessage = readFailureMessage
                return
            }
            readFiles(urls)
        }
    }

    private var readFailureMessage: String {
        if ImportHost.isLiveContainerGuest {
            return "Spotmark could not read the selected file(s). In LiveContainer, hold Spotmark, open Settings, enable Fix File Picker, then reopen Spotmark."
        }
        return "Spotmark could not read the selected file(s). Copy them into Files and try again."
    }

    private func readFiles(_ urls: [URL]) {
        isLoadingFiles = true
        Task { @MainActor in
            let loaded = await Task.detached(priority: .userInitiated) {
                ImportFile.load(from: urls)
            }.value
            isLoadingFiles = false
            finishImportSelection(files: loaded.files, unreadable: loaded.unreadable)
        }
    }

    private func finishImportSelection(files: [ImportFile], unreadable: Int) {
        guard !files.isEmpty else {
            errorMessage = readFailureMessage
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
        activeSheet = .preview(ImportPreviewPayload(batch: batch))
    }
}
