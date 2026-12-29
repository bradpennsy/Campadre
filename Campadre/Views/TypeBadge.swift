import AppKit
import SwiftUI

/// A visit type's icon on its color. Pins on the map have the same head.
struct TypeBadge: View {
    let type: StayType?
    var size: CGFloat = 18

    var body: some View {
        Circle()
            .fill(type.map { Color(hex: $0.colorHex) } ?? .gray)
            .frame(width: size, height: size)
            .overlay { TypeIcon(type: type, size: size * 0.6) }
            // Centers the badge on the first line of text beside it.
            .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4.5 }
            .accessibilityHidden(true)
    }
}

/// A type's icon alone, in black or white, whichever shows up better on its color.
struct TypeIcon: View {
    let type: StayType?
    let size: CGFloat

    var body: some View {
        if let type {
            Image(systemName: type.icon)
                .resizable()
                .scaledToFit()
                .fontWeight(.semibold)
                .foregroundStyle(Color.ink(on: type.colorHex))
                .frame(width: size, height: size)
        }
    }
}

extension NSImage {
    /// A `TypeBadge` as a picture, for menus, which don't show drawn SwiftUI shapes.
    static func badge(for type: StayType) -> NSImage {
        let size: CGFloat = 18
        let ink = NSColor(Color.ink(on: type.colorHex))
        let icon = NSImage(systemSymbolName: type.icon, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 20, weight: .semibold).applying(.init(paletteColors: [ink])))
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            NSColor(Color(hex: type.colorHex)).setFill()
            NSBezierPath(ovalIn: rect).fill()
            if let icon {
                let scale = size * 0.6 / max(icon.size.width, icon.size.height)
                let fitted = NSSize(width: icon.size.width * scale, height: icon.size.height * scale)
                icon.draw(in: NSRect(x: rect.midX - fitted.width / 2, y: rect.midY - fitted.height / 2, width: fitted.width, height: fitted.height))
            }
            return true
        }
        image.isTemplate = false
        return image
    }
}
