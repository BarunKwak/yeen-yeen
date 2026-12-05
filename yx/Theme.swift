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

    // MARK: Seam die

    /// Plain white body; pips are `red`.
    static let dieFace = Color.white
    /// Hairline edge so the white body still reads on cream.
    static let dieEdge = Color(hex: 0x1F1F1B, opacity: 0.12)

    // MARK: Mahjong tile

    /// Face of the GO start tile (Figma `GO BUTTON`).
    static let goTileFace = Color(hex: 0xFFFCF3)

    /// Ivory face, slightly warmer towards the bottom, with a darker side for depth.
    static let tileFace = Color(hex: 0xFBF7EE)
    static let tileFaceShade = Color(hex: 0xEFE6D2)
    static let tileEdge = Color(hex: 0xD6CAB0)
    /// Flower-tile magenta and leaf green, from the traditional chrysanthemum tile.
    static let tilePink = Color(hex: 0xD8479A)
    static let tileGreen = Color(hex: 0x2F8A5B)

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
