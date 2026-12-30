import MapKit
import SwiftUI

/// Light, dark, or whatever the Mac is using.
enum AppTheme: String, CaseIterable, Identifiable {
    case auto, light, dark

    var id: Self { self }
    var name: String { rawValue.capitalized }

    var appearance: NSAppearance? {
        switch self {
        case .auto: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// How the state maps and trip maps are drawn.
enum StateMapStyle: String, CaseIterable, Identifiable {
    case standard, satellite

    var id: Self { self }
    var name: String { rawValue.capitalized }

    var mapStyle: MapStyle {
        switch self {
        case .standard: .standard(pointsOfInterest: .all)
        case .satellite: .hybrid(pointsOfInterest: .all)
        }
    }
}

/// Names the settings are saved under.
enum PreferenceKey {
    static let theme = "theme"
    static let mapStyle = "stateMapStyle"
    static let textSize = "textSize"
    static let mode = "mode"
    static let longDrive = "longDrive"
    /// Hours. Drives longer than this are pointed out.
    static let usualLongDrive = 5
}

extension View {
    /// Keeps the whole app, including its alerts and panels, in the chosen theme.
    func followsTheme() -> some View { modifier(ThemeFollower()) }
}

private struct ThemeFollower: ViewModifier {
    @AppStorage(PreferenceKey.theme) private var theme = AppTheme.auto

    func body(content: Content) -> some View {
        content.onChange(of: theme, initial: true) { NSApp.appearance = theme.appearance }
    }
}
