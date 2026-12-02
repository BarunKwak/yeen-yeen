import SwiftUI

/// Single place for colors, type and shape. Everything here is a placeholder until the design is final;
/// swap the values below and the whole app follows.
///
/// Light mode only for v0. TODO(design): add dark-mode variants once the palette is finalized.
struct Theme {
    // MARK: Colors

    // TODO(design): replace placeholder hex values with the final palette.
    static let green = Color(hex: 0x0F5B3F)
    static let cream = Color(hex: 0xF6EFD9)
    static let red = Color(hex: 0xC8322B)

    /// Text on cream.
    static let ink = Color(hex: 0x1F1F1B)
    /// Secondary text on cream.
    static let inkMuted = Color(hex: 0x1F1F1B, opacity: 0.55)
    /// Text on green.
    static let onGreen = cream
    /// Hairline between the two faces.
    static let hairline = Color(hex: 0x1F1F1B, opacity: 0.12)

    // MARK: Neon (seam button: Begin Chat / phase ring / End Chat)

    /// Hong Kong sign pink. Stroke, text and glow all use it.
    static let neon = Color(hex: 0xFF3B7F)
    /// Dark housing behind the tube so the sign reads the same on cream and on green.
    static let neonHousing = Color(hex: 0x1A1A1E)
    /// Faint tube colour for the unfilled part of the ring.
    static let neonOff = Color(hex: 0xFF3B7F, opacity: 0.22)
    /// Slow breathing glow. Off by default; the glow itself is always on.
    static let neonPulse = false
    static let neonPulseDuration: Double = 1.6

    // MARK: Type

    // TODO(design): swap for the custom typeface. Register the font file under UIAppFonts in Info.plist,
    // set `customFamily` to its PostScript family name, and the helpers below pick it up.
    static let customFamily: String? = nil

    /// Big display type: countdown digits, "WAIT ONE MOMENT".
    static func display(_ size: CGFloat) -> Font {
        if let family = customFamily {
            return .custom(family, size: size)
        }
        return .system(size: size, weight: .black, design: .rounded)
    }

    /// Transcript body copy.
    static func body(_ size: CGFloat) -> Font {
        if let family = customFamily {
            return .custom(family, size: size)
        }
        return .system(size: size, weight: .semibold, design: .rounded)
    }

    /// Small all-caps labels.
    static func label(_ size: CGFloat) -> Font {
        if let family = customFamily {
            return .custom(family, size: size)
        }
        return .system(size: size, weight: .bold, design: .rounded)
    }

    // MARK: Shape & spacing

    static let cornerRadius: CGFloat = 28
    static let facePadding: CGFloat = 28
}

extension View {
    /// Two stacked shadows approximate a neon tube's halo: a tight bright one and a wide soft one.
    /// `intensity` scales both, so the optional pulse can breathe them.
    func neonGlow(_ color: Color = Theme.neon, intensity: Double = 1) -> some View {
        self
            .shadow(color: color.opacity(0.9 * intensity), radius: 4)
            .shadow(color: color.opacity(0.45 * intensity), radius: 14)
    }
}

extension Color {
    /// `Color(hex: 0xRRGGBB)`
    init(hex: UInt32, opacity: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }
}

#Preview("Theme swatches") {
    VStack(spacing: 16) {
        ForEach(
            [("green", Theme.green), ("cream", Theme.cream), ("red", Theme.red), ("ink", Theme.ink)],
            id: \.0
        ) { name, color in
            HStack {
                RoundedRectangle(cornerRadius: 12).fill(color).frame(width: 64, height: 44)
                Text(name).font(Theme.label(16))
                Spacer()
            }
        }
        Text("3").font(Theme.display(96)).foregroundStyle(Theme.green)
        Text("Hi! Could we get a table for two?").font(Theme.body(22)).foregroundStyle(Theme.ink)
        Text("WAIT ONE MOMENT").font(Theme.label(14)).foregroundStyle(Theme.red)
    }
    .padding()
    .background(Theme.cream)
}
