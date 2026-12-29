import SwiftUI

struct ImportPreviewView: View {
    @EnvironmentObject private var store: SpotmarkStore
    @Environment(\.dismiss) private var dismiss

    let batch: ImportBatch
    let onImported: (_ summary: ImportSummary, _ label: String) -> Void

    @State private var errorMessage: String?

    private var impact: ImportSummary {
        store.impact(of: batch)
    }

    private var previewPlaces: [ImportedPlace] {
        Array(batch.places.prefix(50))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                SpotmarkTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        summaryCard
                        if !batch.categoryNames.isEmpty {
                            listsCard
                        }
                        if !batch.issues.isEmpty {
                            issuesCard
                        }
                        placesSection
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle("Review import")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(SpotmarkTheme.secondaryInk)
                        .accessibilityIdentifier("preview.cancel")
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(SpotmarkTheme.danger)
                    }
                    Button {
                        importNow()
                    } label: {
                        Label("Import \(batch.places.count) \(batch.places.count == 1 ? "place" : "places")", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(SpotmarkPrimaryButtonStyle())
                    .accessibilityIdentifier("preview.import")
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 10)
                .background(
                    SpotmarkTheme.background
                        .overlay(alignment: .top) { Divider().overlay(SpotmarkTheme.hairline) }
                )
            }
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(SpotmarkTheme.tealSoft)
                        .frame(width: 44, height: 44)
                    Image(systemName: "tray.and.arrow.down.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(SpotmarkTheme.teal)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(batch.places.count) \(batch.places.count == 1 ? "place" : "places") ready")
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .foregroundStyle(SpotmarkTheme.ink)
                    Text("\(batch.rawRows) rows from \(batch.fileNames.count) \(batch.fileNames.count == 1 ? "file" : "files")")
                        .font(.footnote)
                        .foregroundStyle(SpotmarkTheme.secondaryInk)
                }
            }

            HStack(spacing: 8) {
                statBox(value: "\(impact.added)", label: "new")
                statBox(value: "\(impact.merged)", label: "will update")
                statBox(value: "\(batch.mergedInBatch)", label: "merged in files")
            }

            Text(impact.added == 0 && impact.merged > 0
                 ? "Every place in this batch already exists. Importing will add any new lists, tags, notes or missing details without creating duplicates."
                 : "Duplicates are matched by Place ID, Maps reference, URL, or name with nearby coordinates. Missing details stay editable after import.")
                .font(.caption)
                .foregroundStyle(SpotmarkTheme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)

            if !batch.fileNames.isEmpty {
                Text(batch.fileNames.joined(separator: " · "))
                    .font(.caption2)
                    .foregroundStyle(SpotmarkTheme.tertiaryInk)
                    .lineLimit(3)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .spotmarkCard(cornerRadius: 20)
    }

    private func statBox(value: String, label: String) -> some View {
        VStack(spacing: 1) {
            Text(value)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(SpotmarkTheme.ink)
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(SpotmarkTheme.secondaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(SpotmarkTheme.surfaceMuted.opacity(0.7))
        )
    }

    private var listsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SpotmarkSectionLabel(text: "Lists in this import")
            FlowLayout(spacing: 7) {
                ForEach(batch.categoryNames, id: \.self) { name in
                    let count = batch.places.filter { place in
                        place.categoryNames.contains { TextNormalizer.fold($0) == TextNormalizer.fold(name) }
                    }.count
                    let category = store.category(named: name) ?? Category(
                        id: name,
                        name: name,
                        colorHex: CategoryPalette.colorHex(forName: name),
                        createdAt: Date()
                    )
                    HStack(spacing: 5) {
                        SpotmarkCategoryPill(category: category)
                        Text("\(count)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(SpotmarkTheme.secondaryInk)
                            .padding(.trailing, 3)
                    }
                }
            }
            Text("CSV list names come from filenames. Saved Places.json becomes “Starred places” unless the file names a list.")
                .font(.caption)
                .foregroundStyle(SpotmarkTheme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .spotmarkCard(cornerRadius: 18)
    }

    private var issuesCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(SpotmarkTheme.warning)
                Text("\(batch.issues.count) \(batch.issues.count == 1 ? "thing" : "things") to check")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(SpotmarkTheme.ink)
            }
            ForEach(Array(batch.issues.prefix(6).enumerated()), id: \.offset) { _, issue in
                HStack(alignment: .top, spacing: 7) {
                    Text("•")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(SpotmarkTheme.warning)
                    Text(issue)
                        .font(.footnote)
                        .foregroundStyle(SpotmarkTheme.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if batch.issues.count > 6 {
                Text("and \(batch.issues.count - 6) more notes")
                    .font(.caption)
                    .foregroundStyle(SpotmarkTheme.warning)
            }
            Text("Ambiguous links are never guessed: the row is kept with the data that was actually present, marked Needs review in your library.")
                .font(.caption)
                .foregroundStyle(SpotmarkTheme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(SpotmarkTheme.warningBackground.opacity(0.75))
        )
    }

    private var placesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                SpotmarkSectionLabel(text: "What will be imported")
                Spacer()
                Text("\(batch.places.count) total")
                    .font(.caption)
                    .foregroundStyle(SpotmarkTheme.tertiaryInk)
            }
            VStack(spacing: 10) {
                ForEach(Array(previewPlaces.enumerated()), id: \.offset) { _, place in
                    previewRow(place)
                }
            }
            if batch.places.count > previewPlaces.count {
                Text("and \(batch.places.count - previewPlaces.count) more places; all \(batch.places.count) will be imported.")
                    .font(.caption)
                    .foregroundStyle(SpotmarkTheme.secondaryInk)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 2)
            }
        }
    }

    private func previewRow(_ place: ImportedPlace) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(place.name)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(SpotmarkTheme.ink)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if place.needsReview {
                    NeedsReviewPill()
                }
            }
            let location = [place.city, place.address].filter { !$0.trimmed.isEmpty }.joined(separator: " · ")
            HStack(alignment: .top, spacing: 5) {
                Image(systemName: place.hasCoordinates ? "mappin.and.ellipse" : "mappin.slash")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(SpotmarkTheme.secondaryInk)
                    .padding(.top, 2)
                Text(location.isEmpty ? (place.hasCoordinates ? coordinateLabel(place) : "No city, address or coordinates") : location)
                    .font(.caption)
                    .foregroundStyle(SpotmarkTheme.secondaryInk)
                    .lineLimit(2)
                if place.hasCoordinates && !location.isEmpty {
                    Text("· \(coordinateLabel(place))")
                        .font(.caption)
                        .foregroundStyle(SpotmarkTheme.tertiaryInk)
                        .lineLimit(1)
                }
            }
            if !place.categoryNames.isEmpty || !place.tags.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(place.categoryNames, id: \.self) { name in
                        let category = store.category(named: name) ?? Category(
                            id: name,
                            name: name,
                            colorHex: CategoryPalette.colorHex(forName: name),
                            createdAt: Date()
                        )
                        SpotmarkCategoryPill(category: category)
                    }
                    ForEach(Array(place.tags.prefix(4)), id: \.self) { tag in
                        SpotmarkTagChip(name: tag)
                    }
                }
            }
            if !place.note.trimmed.isEmpty {
                Text(place.note.replacingOccurrences(of: "\n", with: " · "))
                    .font(.footnote)
                    .foregroundStyle(SpotmarkTheme.secondaryInk)
                    .italic()
                    .lineLimit(2)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .spotmarkCard(cornerRadius: 16)
    }

    private func coordinateLabel(_ place: ImportedPlace) -> String {
        guard let coordinate = place.coordinate else { return "" }
        return String(format: "%.4f, %.4f", locale: Locale(identifier: "en_US_POSIX"), coordinate.latitude, coordinate.longitude)
    }

    private func importNow() {
        let summary = store.importBatch(batch)
        onImported(summary, batch.fileNames.joined(separator: " · "))
        dismiss()
    }
}
