import SwiftUI

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let red, green, blue, alpha: Double
        switch cleaned.count {
        case 8:
            red = Double((value >> 24) & 0xFF) / 255
            green = Double((value >> 16) & 0xFF) / 255
            blue = Double((value >> 8) & 0xFF) / 255
            alpha = Double(value & 0xFF) / 255
        case 6:
            red = Double((value >> 16) & 0xFF) / 255
            green = Double((value >> 8) & 0xFF) / 255
            blue = Double(value & 0xFF) / 255
            alpha = 1
        default:
            red = 0.5; green = 0.5; blue = 0.5; alpha = 1
        }
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }
}

enum SpotmarkTheme {
    static let background = Color(hex: "#F7F3EA")
    static let surface = Color(hex: "#FFFDF8")
    static let surfaceMuted = Color(hex: "#EFE8DA")
    static let ink = Color(hex: "#1D2B26")
    static let secondaryInk = Color(hex: "#5F6F67")
    static let tertiaryInk = Color(hex: "#8B9790")
    static let accent = Color(hex: "#D9552A")
    static let accentSoft = Color(hex: "#FBE5DB")
    static let accentDeep = Color(hex: "#A83C1A")
    static let teal = Color(hex: "#1F6F63")
    static let tealSoft = Color(hex: "#DDEDE7")
    static let hairline = Color(hex: "#E4DCCD")
    static let warning = Color(hex: "#7D5300")
    static let warningBackground = Color(hex: "#FFF1D3")
    static let danger = Color(hex: "#B3261E")
    static let cornerRadius: CGFloat = 20
}

extension Category {
    var color: Color { Color(hex: colorHex) }
}

struct SpotmarkCategoryPill: View {
    let name: String
    let color: Color
    var selected: Bool

    init(name: String, colorHex: String, selected: Bool = false) {
        self.name = name
        self.color = Color(hex: colorHex)
        self.selected = selected
    }

    init(category: Category, selected: Bool = false) {
        self.name = category.name
        self.color = category.color
        self.selected = selected
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(selected ? Color.white.opacity(0.92) : color)
                .frame(width: 7, height: 7)
            Text(name)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .foregroundStyle(selected ? Color.white : SpotmarkTheme.ink)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(
            Capsule(style: .continuous)
                .fill(selected ? color : color.opacity(0.13))
        )
    }
}

struct SpotmarkTagChip: View {
    let name: String
    var selected: Bool = false
    var showHash: Bool = true

    var body: some View {
        Text(showHash ? "#\(name)" : name)
            .font(.caption.weight(.medium))
            .lineLimit(1)
            .foregroundStyle(selected ? Color.white : SpotmarkTheme.secondaryInk)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule(style: .continuous)
                    .fill(selected ? SpotmarkTheme.ink : SpotmarkTheme.surfaceMuted)
            )
    }
}

struct SpotmarkPrimaryButtonStyle: ButtonStyle {
    var fill: Color = SpotmarkTheme.accent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(fill.opacity(configuration.isPressed ? 0.82 : 1))
            )
    }
}

struct SpotmarkSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(SpotmarkTheme.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(SpotmarkTheme.surface.opacity(configuration.isPressed ? 0.65 : 1))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(SpotmarkTheme.hairline, lineWidth: 1)
                    )
            )
    }
}

struct SpotmarkSectionLabel: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.caption2.weight(.bold))
            .tracking(1.2)
            .foregroundStyle(SpotmarkTheme.secondaryInk)
    }
}
