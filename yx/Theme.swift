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

    /// The type ramp. Every piece of text in the app names one of these levels; nothing picks a point
    /// size on its own. Three weight bands: 900 for everything that announces (hero, display, tile
    /// glyphs, headline), 600 for everything that is read (body, and the transcript ladder below), 700
    /// for everything tapped or tagged (button, label, token).
    ///
    /// The two faces share the ramp so they mirror across the hairline. The one level that differs is
    /// `body`: PingFang HK sets visibly smaller than Nunito at the same point size, so side 2's body is
    /// 4 pt larger (22 → 26). Display levels stay equal on both faces.
    enum TextStyle: CaseIterable {
        /// Countdown digit (132), tabular figures so 3-2-1 hold their centre.
        case hero
        /// Hello! / 你好!, Bye! / 拜拜! (88, tracking −1).
        case display
        /// G and O on the GO tile (48).
        case tileGlyph
        /// The GO tile's "2" index (34, weight 800): the Figma component 1 : 1, the one weight outside
        /// the bands.
        case tileIndex
        /// Phase headlines: Speak now, Listening…, Translating…, Wait, errors, One moment (36).
        case headline
        /// Copy and every secondary line (22 on side 1, 26 on side 2). Secondaries dim to 55% in the
        /// view; the ramp only sets type.
        case body
        /// Done / Skip / Retry / End Conversation (18), the Figma `Button 18` style.
        case button
        /// Speaker label You / 對方 (15, tracking 3, set in caps by the view).
        case label
        /// The Turn / 輪到你 token (13, tracking 2).
        case token

        func size(for side: Side?) -> CGFloat {
            switch self {
            case .hero: return 132
            case .display: return 88
            case .tileGlyph: return 48
            case .tileIndex: return 34
            case .headline: return 36
            case .body: return side == .side2 ? 26 : 22
            case .button: return 18
            case .label: return 15
            case .token: return 13
            }
        }

        var weight: CGFloat {
            switch self {
            case .hero, .display, .tileGlyph, .headline: return 900
            case .tileIndex: return 800
            case .body: return 600
            case .button, .label, .token: return 700
            }
        }

        var tracking: CGFloat {
            switch self {
            case .display: return -1
            case .label: return 3
            case .token: return 2
            default: return 0
            }
        }
    }

    /// The font for a level. Pass `side` for levels that differ between faces (`body`).
    static func font(_ style: TextStyle, side: Side? = nil) -> Font {
        var font = nunito(style.size(for: side), wght: style.weight)
        if style == .hero { font = font.monospacedDigit() }
        return font
    }

    /// The transcript line's sizes, largest first: the fluid extension of `body`. A word or two is set
    /// at 56 and each longer line steps down (~1.15× per step) to the base 28; `transcriptMinimumScale`
    /// then lets it shrink to ≈ 22 (side 1's body size) before it scrolls. Weight 600 like `body`.
    static let transcriptLadder: [CGFloat] = [56, 50, 44, 38, 33, 28]
    static let transcriptMinimumScale: CGFloat = 0.8

    static func transcript(_ size: CGFloat) -> Font {
        nunito(size, wght: TextStyle.body.weight)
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

extension View {
    /// Font and tracking for a level of `Theme.TextStyle`; the one way text gets its type.
    func textStyle(_ style: Theme.TextStyle, side: Side? = nil) -> some View {
        font(Theme.font(style, side: side)).tracking(style.tracking)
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
                Text(name).textStyle(.label)
                Spacer()
            }
        }
    }
    .padding()
    .background(Theme.cream)
}

/// Every level of the ramp once per face, in that face's colours and language.
#Preview("Type specimen") {
    HStack(spacing: 0) {
        TypeSpecimen(side: .side1)
        TypeSpecimen(side: .side2)
    }
}

private struct TypeSpecimen: View {
    let side: Side

    var body: some View {
        let s = side == .side2
        VStack(alignment: .leading, spacing: 14) {
            Text("3").textStyle(.hero)
            Text(s ? "你好!" : "Hello!").textStyle(.display)
            HStack(spacing: 12) {
                Text("G").textStyle(.tileGlyph)
                Text("2").textStyle(.tileIndex)
            }
            Text(s ? "請說話" : "Speak now").textStyle(.headline)
            Text(s ? "請稍候，稍後輪到你" : "You will be speaking first").textStyle(.body, side: side)
            Text(s ? "請稍候" : "One moment").textStyle(.body, side: side).opacity(0.55)
            Text(s ? "完成" : "Done").textStyle(.button)
            Text(s ? "對方" : "You").textStyle(.label).textCase(.uppercase)
            Text(s ? "輪到你" : "Turn").textStyle(.token)
        }
        .foregroundStyle(s ? Theme.onGreen : Theme.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(24)
        .background(s ? Theme.green : Theme.cream)
    }
}
