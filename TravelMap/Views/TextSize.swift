import SwiftUI

/// How large the app's own text is. macOS has no system-wide setting that apps like this one follow.
enum TextSize: String, CaseIterable, Identifiable {
    case standard, large, extraLarge

    var id: Self { self }

    var name: String {
        switch self {
        case .standard: "Standard"
        case .large: "Large"
        case .extraLarge: "Extra Large"
        }
    }

    var scale: CGFloat {
        switch self {
        case .standard: 1
        case .large: 1.2
        case .extraLarge: 1.4
        }
    }

    /// Room the side panels and the window need beyond their usual size.
    var extraWidth: CGFloat { (scale - 1) * 200 }

    /// The next size up, or nil at the largest.
    var bigger: TextSize? {
        switch self {
        case .standard: .large
        case .large: .extraLarge
        case .extraLarge: nil
        }
    }

    /// The next size down, or nil at the smallest.
    var smaller: TextSize? {
        switch self {
        case .standard: nil
        case .large: .standard
        case .extraLarge: .large
        }
    }
}

enum TextRole {
    case title, heading, body, note

    var points: CGFloat {
        switch self {
        case .title: 17
        case .heading, .body: 13
        case .note: 12
        }
    }

    var weight: Font.Weight { self == .title || self == .heading ? .semibold : .regular }
}

extension View {
    /// Sets the font for a kind of text, at the size chosen in Settings.
    /// Keep it off anything with a toolbar: setting any control size there squeezes the round buttons into ovals.
    func text(_ role: TextRole) -> some View { modifier(ChosenTextSize(role: role)) }

    /// Explanations and labels: quieter than the main text, but still easy to read.
    func note() -> some View { text(.note).foregroundStyle(Color.note) }
}

extension Button where Label == ButtonText {
    /// A button whose words follow the chosen size. Buttons ignore the font set around them.
    init(sized title: String, systemImage: String? = nil, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role: role, action: action) { ButtonText(title: title, systemImage: systemImage) }
    }
}

struct ButtonText: View {
    let title: String
    let systemImage: String?

    var body: some View {
        if let systemImage {
            Label(title, systemImage: systemImage).text(.body)
        } else {
            Text(title).text(.body)
        }
    }
}

private struct ChosenTextSize: ViewModifier {
    let role: TextRole
    @AppStorage(PreferenceKey.textSize) private var size = TextSize.standard

    func body(content: Content) -> some View {
        content
            .font(.system(size: role.points * size.scale, weight: role.weight))
            .controlSize(size == .standard ? .regular : .large)
    }
}
