import SwiftUI

struct PlaceCard: View {
    let place: Place
    let categories: [Category]
    let onOpen: () -> Void
    let onNavigate: () -> Void

    private var accentColor: Color {
        categories.first?.color ?? SpotmarkTheme.teal
    }

    private var visibleCategories: [Category] {
        Array(categories.prefix(2))
    }

    private var visibleTags: [String] {
        Array(place.tags.prefix(3))
    }

    private var extraTagCount: Int {
        max(0, place.tags.count - visibleTags.count)
    }

    private var notePreview: String {
        place.note
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(accentColor)
                .frame(width: 4)
                .padding(.vertical, 16)
                .padding(.leading, 12)

            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(place.name)
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .foregroundStyle(SpotmarkTheme.ink)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                        Spacer(minLength: 0)
                    }

                    if place.needsReview {
                        NeedsReviewPill()
                    }

                    if !place.displayLocation.isEmpty {
                        HStack(alignment: .top, spacing: 5) {
                            Image(systemName: "mappin")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(SpotmarkTheme.secondaryInk)
                                .padding(.top, 2)
                            Text(place.displayLocation)
                                .font(.caption)
                                .foregroundStyle(SpotmarkTheme.secondaryInk)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                    }

                    if !visibleCategories.isEmpty || !visibleTags.isEmpty {
                        FlowLayout(spacing: 6) {
                            ForEach(visibleCategories) { category in
                                SpotmarkCategoryPill(category: category)
                            }
                            ForEach(visibleTags, id: \.self) { tag in
                                SpotmarkTagChip(name: tag)
                            }
                            if extraTagCount > 0 {
                                Text("+\(extraTagCount)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(SpotmarkTheme.tertiaryInk)
                                    .padding(.vertical, 6)
                            }
                        }
                    }

                    if !notePreview.isEmpty {
                        Text(notePreview)
                            .font(.footnote)
                            .foregroundStyle(SpotmarkTheme.secondaryInk)
                            .italic()
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open \(place.name)")
            .accessibilityIdentifier("place.open.\(place.name)")

            Button(action: onNavigate) {
                ZStack {
                    Circle()
                        .fill(SpotmarkTheme.accentSoft)
                        .frame(width: 42, height: 42)
                    Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(SpotmarkTheme.accent)
                }
            }
            .buttonStyle(.plain)
            .padding(.trailing, 12)
            .accessibilityLabel("Navigate to \(place.name) in Google Maps")
            .accessibilityIdentifier("place.navigate.\(place.name)")
        }
        .spotmarkCard()
    }
}
