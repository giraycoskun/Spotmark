import SwiftUI
import UIKit

struct PlaceDetailView: View {
    @EnvironmentObject private var store: SpotmarkStore
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    let placeId: String
    @State private var showEdit = false
    @State private var showDeleteConfirm = false
    @State private var copiedPlaceId = false
    @State private var actionError: String?

    var body: some View {
        Group {
            if let place = store.place(id: placeId) {
                content(place)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                showEdit = true
                            } label: {
                                Label("Edit", systemImage: "pencil")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .accessibilityLabel("Edit place")
                            .accessibilityIdentifier("detail.edit")
                        }
                    }
                    .sheet(isPresented: $showEdit) {
                        if let latest = store.place(id: placeId) {
                            NavigationStack {
                                PlaceEditView(mode: .edit(latest))
                            }
                            .environmentObject(store)
                        }
                    }
                    .confirmationDialog(
                        "Delete this place?",
                        isPresented: $showDeleteConfirm,
                        titleVisibility: .visible
                    ) {
                        Button("Delete \(place.name)", role: .destructive) {
                            store.deletePlace(id: placeId)
                            dismiss()
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("This removes it from Spotmark on this device. Google Maps is not changed.")
                    }
            } else {
                removedView
            }
        }
        .background(SpotmarkTheme.background.ignoresSafeArea())
        .navigationTitle("Place")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .alert("Google Maps", isPresented: Binding(
            get: { actionError != nil },
            set: { if !$0 { actionError = nil } }
        )) {
            Button("OK", role: .cancel) { actionError = nil }
        } message: {
            Text(actionError ?? "")
        }
    }

    private func content(_ place: Place) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                heroCard(place)
                if place.needsReview {
                    reviewBanner
                } else if !place.missingMetadataLabels.isEmpty {
                    MissingDetailsBanner(
                        text: "Not set: \(place.missingMetadataLabels.joined(separator: ", ")). Tap Edit details to add them."
                    )
                }
                actionButtons(place)
                noteCard(place)
                detailsCard(place)
                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Label("Delete place", systemImage: "trash")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .accessibilityIdentifier("detail.delete")
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 36)
        }
    }

    private var reviewBanner: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(SpotmarkTheme.warning)
            VStack(alignment: .leading, spacing: 3) {
                Text("Needs review")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(SpotmarkTheme.ink)
                Text("This link did not identify one place, so Spotmark saved only the details you confirmed. Check the name and fill in anything missing.")
                    .font(.footnote)
                    .foregroundStyle(SpotmarkTheme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(SpotmarkTheme.warningBackground)
        )
    }

    private func heroCard(_ place: Place) -> some View {
        let categories = store.catalog.categories(for: place)
        let accent = categories.first?.color ?? SpotmarkTheme.teal
        return VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(accent)
                .frame(height: 6)
            VStack(alignment: .leading, spacing: 12) {
                if !categories.isEmpty {
                    FlowLayout(spacing: 7) {
                        ForEach(categories) { category in
                            SpotmarkCategoryPill(category: category)
                        }
                    }
                }
                Text(place.name)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(SpotmarkTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("detail.name")
                if !place.displayLocation.isEmpty {
                    HStack(alignment: .top, spacing: 7) {
                        Image(systemName: "mappin.and.ellipse")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(SpotmarkTheme.secondaryInk)
                            .padding(.top, 1)
                        Text(place.displayLocation)
                            .font(.subheadline)
                            .foregroundStyle(SpotmarkTheme.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if !place.tags.isEmpty {
                    FlowLayout(spacing: 7) {
                        ForEach(place.tags, id: \.self) { tag in
                            SpotmarkTagChip(name: tag)
                        }
                    }
                } else if categories.isEmpty && place.displayLocation.isEmpty {
                    Text("Add a city, list or tags to make this place easier to find.")
                        .font(.footnote)
                        .foregroundStyle(SpotmarkTheme.secondaryInk)
                }
            }
            .padding(18)
        }
        .background(SpotmarkTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(SpotmarkTheme.hairline, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.045), radius: 10, x: 0, y: 4)
    }

    private func actionButtons(_ place: Place) -> some View {
        let navigationURL = GoogleMapsNavigation.navigationURL(for: place)
        let placeURL = GoogleMapsNavigation.placeURL(for: place)
        return VStack(spacing: 10) {
            Button {
                open(navigationURL, label: "Navigation")
            } label: {
                Label("Navigate in Google Maps", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
            }
            .buttonStyle(SpotmarkPrimaryButtonStyle())
            .disabled(navigationURL == nil)
            .opacity(navigationURL == nil ? 0.45 : 1)
            .accessibilityIdentifier("detail.navigate")

            HStack(spacing: 10) {
                Button {
                    open(placeURL, label: "Google Maps")
                } label: {
                    Label("Open place", systemImage: "map")
                }
                .buttonStyle(SpotmarkSecondaryButtonStyle())
                .disabled(placeURL == nil)
                .opacity(placeURL == nil ? 0.45 : 1)
                .accessibilityIdentifier("detail.openPlace")

                Button {
                    showEdit = true
                } label: {
                    Label("Edit details", systemImage: "pencil")
                }
                .buttonStyle(SpotmarkSecondaryButtonStyle())
                .accessibilityIdentifier("detail.editDetails")
            }

            Text("Opens Google Maps with driving directions. If Google Maps is not installed, the link opens in your browser.")
                .font(.caption2)
                .foregroundStyle(SpotmarkTheme.tertiaryInk)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    private func noteCard(_ place: Place) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SpotmarkSectionLabel(text: "Personal note")
            if place.note.trimmed.isEmpty {
                Text("No note yet. Add one from Edit details.")
                    .font(.subheadline)
                    .foregroundStyle(SpotmarkTheme.secondaryInk)
            } else {
                Text(place.note)
                    .font(.body)
                    .foregroundStyle(SpotmarkTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("detail.note")
                if place.noteWasEdited {
                    Divider().overlay(SpotmarkTheme.hairline)
                    Text("Original Takeout note")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(SpotmarkTheme.secondaryInk)
                    Text(place.importedNote)
                        .font(.footnote)
                        .foregroundStyle(SpotmarkTheme.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .spotmarkCard(cornerRadius: 18)
    }

    private func detailsCard(_ place: Place) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SpotmarkSectionLabel(text: "Details")
                .padding(.bottom, 12)

            InfoRow(label: "City", value: place.city, emptyText: "Not set")
            rowDivider
            InfoRow(label: "Address", value: place.address, emptyText: "Not set")
            rowDivider
            InfoRow(label: "Coordinates", value: coordinateText(place), emptyText: "Not set", monospaced: place.hasCoordinates)
            rowDivider
            placeIdRow(place)
            if !place.featureId.isEmpty {
                rowDivider
                InfoRow(label: "Maps reference", value: place.featureId, emptyText: "Not set", monospaced: true, selectable: true)
            }
            rowDivider
            sourceLinkRow(place)
            rowDivider
            InfoRow(label: "Source", value: place.source.label, emptyText: "")
            rowDivider
            InfoRow(label: "Added", value: place.createdAt.formatted(date: .abbreviated, time: .omitted), emptyText: "")
        }
        .padding(16)
        .spotmarkCard(cornerRadius: 18)
    }

    private var rowDivider: some View {
        Divider()
            .overlay(SpotmarkTheme.hairline)
            .padding(.vertical, 10)
    }

    private func placeIdRow(_ place: Place) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("Place ID")
                .font(.caption.weight(.semibold))
                .foregroundStyle(SpotmarkTheme.secondaryInk)
                .frame(width: 96, alignment: .leading)
            if place.placeId.trimmed.isEmpty {
                Text("Not set")
                    .font(.subheadline)
                    .foregroundStyle(SpotmarkTheme.tertiaryInk)
                Spacer(minLength: 0)
            } else {
                Text(place.placeId)
                    .font(.footnote.monospaced())
                    .foregroundStyle(SpotmarkTheme.ink)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button {
                    UIPasteboard.general.string = place.placeId
                    copiedPlaceId = true
                    Task {
                        try? await Task.sleep(nanoseconds: 1_500_000_000)
                        copiedPlaceId = false
                    }
                } label: {
                    Image(systemName: copiedPlaceId ? "checkmark" : "doc.on.doc")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(SpotmarkTheme.accent)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Copy Place ID")
            }
        }
    }

    private func sourceLinkRow(_ place: Place) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("Source link")
                .font(.caption.weight(.semibold))
                .foregroundStyle(SpotmarkTheme.secondaryInk)
                .frame(width: 96, alignment: .leading)
            if let url = URL(string: place.sourceURL), !place.sourceURL.trimmed.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(url.host?.replacingOccurrences(of: "www.", with: "") ?? place.sourceURL)
                        .font(.subheadline)
                        .foregroundStyle(SpotmarkTheme.ink)
                        .lineLimit(1)
                    Button("Open link") {
                        openURL(url)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SpotmarkTheme.accent)
                }
                Spacer(minLength: 0)
            } else {
                Text("Not set")
                    .font(.subheadline)
                    .foregroundStyle(SpotmarkTheme.tertiaryInk)
                Spacer(minLength: 0)
            }
        }
    }

    private func coordinateText(_ place: Place) -> String {
        guard let coordinate = place.coordinate else { return "" }
        return String(format: "%.6f, %.6f", locale: Locale(identifier: "en_US_POSIX"), coordinate.latitude, coordinate.longitude)
    }

    private func open(_ url: URL?, label: String) {
        guard let url else {
            actionError = "This place does not have enough information to open \(label) in Google Maps yet. Add a name or coordinates first."
            return
        }
        openURL(url) { accepted in
            if !accepted {
                actionError = "This device could not open the Google Maps link."
            }
        }
    }

    private var removedView: some View {
        VStack(spacing: 10) {
            Image(systemName: "mappin.slash")
                .font(.title2)
                .foregroundStyle(SpotmarkTheme.tertiaryInk)
            Text("This place was removed")
                .font(.headline.weight(.bold))
                .fontDesign(.rounded)
                .foregroundStyle(SpotmarkTheme.ink)
            Button("Go back") { dismiss() }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SpotmarkTheme.accent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct InfoRow: View {
    let label: String
    let value: String
    let emptyText: String
    var monospaced: Bool = false
    var selectable: Bool = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(SpotmarkTheme.secondaryInk)
                .frame(width: 96, alignment: .leading)
            if value.trimmed.isEmpty {
                Text(emptyText)
                    .font(.subheadline)
                    .foregroundStyle(SpotmarkTheme.tertiaryInk)
            } else {
                Text(value)
                    .font(monospaced ? .footnote.monospaced() : .subheadline)
                    .foregroundStyle(SpotmarkTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 0)
        }
    }
}
