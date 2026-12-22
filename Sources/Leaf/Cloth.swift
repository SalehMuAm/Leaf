import AppKit
import SwiftUI

/// The bookcloth a document is bound in. Everything Leaf lays over a page is cut
/// from one cloth, so a document is recognisable by colour, on the shelf and open.
struct Cloth: Equatable, Identifiable {
    let id: String
    let hex: UInt32
    var isPale = false

    static let all = [
        Cloth(id: "ultramarine", hex: 0x1F3FA8),
        Cloth(id: "bottle", hex: 0x0F5B4A),
        Cloth(id: "oxblood", hex: 0x8E1F2F),
        Cloth(id: "aubergine", hex: 0x5B2A55),
        Cloth(id: "petrol", hex: 0x155E75),
        Cloth(id: "vermilion", hex: 0xB93C1A),
        Cloth(id: "soot", hex: 0x2B2624),
        Cloth(id: "bone", hex: 0xE9E2D2, isPale: true)
    ]

    /// Same name, same cloth, on every launch. Swift's own hash is seeded per
    /// process, so this uses FNV-1a.
    static func binding(for name: String) -> Cloth {
        all[Int(stableHash(name) % UInt64(all.count))]
    }

    static func stableHash(_ name: String) -> UInt64 {
        let hash = name.precomposedStringWithCanonicalMapping.lowercased().utf8.reduce(0xcbf2_9ce4_8422_2325) {
            ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01b3
        }
        // FNV's low bits cluster on similar names; fold the high half into them.
        let mixed = (hash ^ (hash >> 33)) &* 0xff51_afd7_ed55_8ccd
        return mixed ^ (mixed >> 33)
    }

    var nsColor: NSColor { NSColor(leafHex: hex) }
    var color: Color { Color(nsColor: nsColor) }
    /// The colour stamped into the cloth.
    var ink: Color { isPale ? LeafStyle.ink : LeafStyle.bone }
    /// The cover board seen past the edge of the page.
    var surround: NSColor {
        nsColor.blended(withFraction: isPale ? 0.14 : 0.34, of: NSColor(leafHex: 0x14100C)) ?? nsColor
    }
    /// Marks on white paper and default buttons, where pale cloth would vanish.
    var mark: Color { isPale ? Color(nsColor: NSColor(leafHex: 0x2B2624)) : color }
}

enum LeafStyle {
    static let bone = Color(nsColor: NSColor(leafHex: 0xF6F1E6))
    static let ink = Color(nsColor: NSColor(leafHex: 0x1D1609))
    static let marigold = Color(nsColor: NSColor(leafHex: 0xF2B531))

    static let stripHeight: CGFloat = 44
    static let boardWidth: CGFloat = 252

    /// Lettering stamped on a spine or a cover.
    static func stamp(_ size: CGFloat) -> Font {
        .system(size: size, weight: .black).width(.compressed)
    }
}

extension NSColor {
    convenience init(leafHex hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 255) / 255,
                  green: CGFloat((hex >> 8) & 255) / 255,
                  blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

/// Flat colour with a one-pixel weave, drawn once and tiled.
struct ClothSurface: View {
    let cloth: Cloth

    private static let weave: NSImage = NSImage(size: NSSize(width: 2, height: 2), flipped: false) { _ in
        NSColor.black.withAlphaComponent(0.075).setFill()
        NSRect(x: 0, y: 0, width: 2, height: 1).fill(using: .sourceOver)
        NSColor.white.withAlphaComponent(0.05).setFill()
        NSRect(x: 0, y: 0, width: 1, height: 2).fill(using: .sourceOver)
        return true
    }

    var body: some View {
        cloth.color.overlay(Rectangle().fill(ImagePaint(image: Image(nsImage: Self.weave))))
    }
}

/// A control stamped on cloth: bare at rest, a pressed panel when it is active.
struct StampedButtonStyle: ButtonStyle {
    let cloth: Cloth
    var isOn = false
    var width: CGFloat? = 28
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        StampedLabel(configuration: configuration, cloth: cloth, isOn: isOn, width: width, isEnabled: isEnabled)
    }

    private struct StampedLabel: View {
        let configuration: Configuration
        let cloth: Cloth
        let isOn: Bool
        let width: CGFloat?
        let isEnabled: Bool
        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isOn ? cloth.color : cloth.ink)
                .padding(.horizontal, width == nil ? 9 : 0)
                .frame(width: width, height: 28)
                .background(fill, in: RoundedRectangle(cornerRadius: 4))
                .contentShape(Rectangle())
                .opacity(isEnabled ? 1 : 0.38)
                .onHover { hovering = $0 }
        }

        private var fill: Color {
            if isOn { return cloth.ink }
            if configuration.isPressed { return cloth.ink.opacity(0.26) }
            return hovering && isEnabled ? cloth.ink.opacity(0.14) : .clear
        }
    }
}
