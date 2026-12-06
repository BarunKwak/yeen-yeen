import CoreText
import SwiftUI
import UIKit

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
    /// Pressed fills for the face buttons: the base colour at 89% per channel (about 11% darker), so a
    /// held button reads as pushed in rather than greyed out. Cream text on `greenPressed` ≈ 10:1,
    /// green text on `creamPressed` ≈ 7:1, both well past WCAG AA.
    static let greenPressed = Color(hex: 0x0D5138)
    static let creamPressed = Color(hex: 0xDBD5C1)

    /// Text on cream.
    static let ink = Color(hex: 0x1F1F1B)
    /// Secondary text on cream.
    static let inkMuted = Color(hex: 0x1F1F1B, opacity: 0.55)
    /// Text on green.
    static let onGreen = cream
    /// Hairline between the two faces.
    static let hairline = Color(hex: 0x1F1F1B, opacity: 0.12)

    // MARK: Mahjong tile

    /// Face of the GO start tile (Figma `GO BUTTON`).
    static let goTileFace = Color(hex: 0xFFFCF3)
    /// The lighter green of the floor tile's squares (Figma `Tile`); its lines are the foundation green.
    static let floorTileGreen = Color(hex: 0x22804D)

    /// Ivory face, slightly warmer towards the bottom, with a darker side for depth.
    static let tileFace = Color(hex: 0xFBF7EE)
    static let tileFaceShade = Color(hex: 0xEFE6D2)
    static let tileEdge = Color(hex: 0xD6CAB0)
    /// Flower-tile magenta and leaf green, from the traditional chrysanthemum tile.
    static let tilePink = Color(hex: 0xD8479A)
    static let tileGreen = Color(hex: 0x2F8A5B)

    // MARK: Type

    /// Big display type: Hello! / Bye!, countdown digits, headlines, the GO tile's G and O. Nunito Black.
    static func display(_ size: CGFloat) -> Font {
        nunito(size, wght: 900)
    }

    /// Transcript body copy and secondary lines. Nunito SemiBold.
    static func body(_ size: CGFloat) -> Font {
        nunito(size, wght: 600)
    }

    /// Small all-caps labels (You / 對方, Turn). Nunito Bold.
    static func label(_ size: CGFloat) -> Font {
        nunito(size, wght: 700)
    }

    /// Button labels: Nunito Bold, the Figma `Button 18` style.
    static func button(_ size: CGFloat) -> Font {
        nunito(size, wght: 700)
    }

    /// Nunito is the app typeface. It ships as a variable font in `yx/Fonts` (SIL Open Font License,
    /// see `OFL.txt` there), is registered at launch by `registerFonts()`, and the weight is set on its
    /// `wght` axis (200…1000). Nunito has no Chinese glyphs, so Chinese falls through to PingFang HK, as
    /// the Figma file does with Noto Sans HK; the cascade list pins the PingFang face nearest `wght`,
    /// because otherwise CoreText picks the fallback weight from the variable font's default instance
    /// (wght 200) and the Chinese comes out thin. Falls back to the rounded system font at the nearest
    /// weight if the Nunito file is missing.
    static func nunito(_ size: CGFloat, wght: CGFloat) -> Font {
        guard !UIFont.fontNames(forFamilyName: "Nunito").isEmpty else {
            return .system(size: size, weight: systemWeight(for: wght), design: .rounded)
        }
        let weightAxis: NSNumber = 0x7767_6874 // 'wght'
        let descriptor = UIFontDescriptor(fontAttributes: [
            .family: "Nunito",
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [weightAxis: wght as NSNumber],
            .cascadeList: [UIFontDescriptor(name: pingFangFace(for: wght), size: size)],
        ])
        return Font(UIFont(descriptor: descriptor, size: size) as CTFont)
    }

    /// PingFang HK has no face heavier than Semibold, so every bold Nunito weight pairs with it (which
    /// is what SF Rounded Black and Semibold fell back to before).
    private static func pingFangFace(for wght: CGFloat) -> String {
        switch wght {
        case 600...: return "PingFangHK-Semibold"
        case 500..<600: return "PingFangHK-Medium"
        default: return "PingFangHK-Regular"
        }
    }

    private static func systemWeight(for wght: CGFloat) -> Font.Weight {
        switch wght {
        case 850...: return .black
        case 750..<850: return .heavy
        case 650..<750: return .bold
        case 550..<650: return .semibold
        case 450..<550: return .medium
        default: return .regular
        }
    }

    /// Registers the bundled fonts for this process; call once at launch, before any view builds.
    static func registerFonts() {
        for url in Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [] {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    // MARK: Shape & spacing

    static let cornerRadius: CGFloat = 28
    static let facePadding: CGFloat = 28
    /// Face buttons (Done, Skip, Retry) and End Conversation.
    static let buttonCornerRadius: CGFloat = 20
    /// Room between a face's action bar and the screen's long edges, on top of the safe-area inset.
    static let buttonMargin: CGFloat = 24
    /// Room between a face's action bar and its outer edge, on top of the safe-area inset there (the
    /// island or the home indicator already keep the bar well off the hardware).
    static let buttonOuterMargin: CGFloat = 12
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
