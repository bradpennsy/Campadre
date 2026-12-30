import AppKit
import SwiftUI

extension Color {
    init(hex: String) {
        let value = UInt32(hex, radix: 16) ?? 0x808080
        self.init(.sRGB, red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }

    /// Six hex digits, or nil for a color that has no plain red-green-blue form.
    var hex: String? {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        func byte(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "%02X%02X%02X", byte(c.redComponent), byte(c.greenComponent), byte(c.blueComponent))
    }

    /// Black or white, whichever reads better on a `hex` background.
    static func ink(on hex: String) -> Color { isLight(hex) ? .black.opacity(0.85) : .white }

    /// For thin lines, which need more contrast than a filled shape: a little lighter or darker where the color would fade into the window.
    static func line(_ hex: String) -> Color {
        let color = NSColor(Color(hex: hex)), isLight = isLight(hex)
        return Color(nsColor: NSColor(name: nil) { appearance in
            let isDarkMode = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return isLight == isDarkMode ? color : color.blended(withFraction: 0.35, of: isDarkMode ? .white : .black) ?? color
        })
    }

    private static func isLight(_ hex: String) -> Bool {
        let value = UInt32(hex, radix: 16) ?? 0x808080
        func linear(_ shift: UInt32) -> Double {
            let v = Double(value >> shift & 0xFF) / 255
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
        // 0.18 is where black and white have equal contrast.
        return luminance > 0.18
    }

    /// For explanations. The system's own secondary gray is too faint for text this small.
    static let note = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.7) : NSColor(white: 0, alpha: 0.64)
    })

    /// Fill for states with nothing recorded.
    static let unvisited = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0.22, green: 0.225, blue: 0.245, alpha: 1)
            : NSColor(srgbRed: 0.84, green: 0.85, blue: 0.87, alpha: 1)
    })
}
