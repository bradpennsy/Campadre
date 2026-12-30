import MapKit
import SwiftUI

/// What's typed in the toolbar's search box, and what it turned up.
@MainActor @Observable
final class PlaceSearch {
    enum Pick {
        case state(USState)
        case place(FoundPlace)
    }

    var query = ""
    private(set) var states: [USState] = []
    private(set) var results: [PlaceSuggestion] = []
    private(set) var message: String?

    /// Whether whole states are listed too.
    @ObservationIgnored private let findsStates: Bool
    /// The most rows to list.
    @ObservationIgnored private let most: Int

    init(findsStates: Bool = true, most: Int = 7) { (self.findsStates, self.most) = (findsStates, most) }

    /// Where the search box is, so the results can line up under it.
    @ObservationIgnored let box = ViewLocator()

    /// Puts the cursor in the search box.
    func focus() { box.startTyping() }

    var isShowingResults: Bool { !states.isEmpty || !results.isEmpty || message != nil }

    func clear() {
        query = ""
        states = []
        results = []
        message = nil
    }

    /// Searches one state or, with no state, the whole country. Meant to be cancelled when the typing changes.
    func run(in state: USState?, near area: MKCoordinateRegion? = nil) async {
        let text = query.trimmingCharacters(in: .whitespaces)
        states = state == nil && findsStates ? PlaceFinder.states(matching: text) : []
        // Old results go right away, so Return can't pick one that doesn't match what's typed.
        results = []
        guard text.count >= 2 else {
            message = nil
            return
        }
        message = "Searching…"
        // Wait for a pause in typing.
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        do {
            let found = try await PlaceFinder.suggestions(matching: text, in: state, near: area)
            guard !Task.isCancelled else { return }
            results = Array(found.prefix(most - min(states.count, most - 1)))
            message = !results.isEmpty || !states.isEmpty ? nil
                : state.map { "Nothing found in \($0.name). You can click the map instead." } ?? "Nothing found in the US."
        } catch {
            guard !Task.isCancelled else { return }
            results = []
            message = "Search isn't working right now. Check your internet connection."
        }
    }

    func pickFirst(in state: USState?, then picked: @escaping (Pick) -> Void) {
        if let first = states.first {
            clear()
            picked(.state(first))
        } else if let first = results.first {
            pick(first, in: state, then: picked)
        }
    }

    func pick(_ result: PlaceSuggestion, in state: USState?, then picked: @escaping (Pick) -> Void) {
        results = []
        states = []
        message = "Finding \(result.name)…"
        let typed = query
        Task {
            let place = try? await PlaceFinder.place(for: result)
            // They typed something else, or left, in the meantime.
            guard query == typed else { return }
            guard let place, state == nil || place.state.code == state?.code else {
                message = place.map { "That turned out to be in \($0.state.name)." }
                    ?? "Couldn't find that spot. Check your internet connection and try again."
                return
            }
            clear()
            picked(.place(place))
        }
    }
}

/// The search box in the toolbar.
struct SearchField: View {
    @Bindable var search: PlaceSearch
    let state: USState?
    var prompt = "Search the US"
    let picked: (PlaceSearch.Pick) -> Void

    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search", text: $search.query, prompt: Text(state.map { "Search \($0.name)" } ?? prompt))
                .labelsHidden()
                .textFieldStyle(.plain)
                .focused($focused)
                .onSubmit { search.pickFirst(in: state, then: picked) }
                .onExitCommand {
                    search.clear()
                    focused = false
                }
            Button("Clear search", systemImage: "xmark.circle.fill") { search.clear() }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .opacity(search.query.isEmpty ? 0 : 1)
                .disabled(search.query.isEmpty)
        }
        .padding(.horizontal, 10)
        // The top bar's height is fixed, so this text stays the size of the rest of it.
        .font(.system(size: 13))
        .frame(width: 340, height: 28)
        .background(search.box.marker)
    }
}

/// The list that drops down under the search box.
struct SearchResults: View {
    let search: PlaceSearch
    let state: USState?
    var stateDetail = "Open this state"
    var width: CGFloat = 340
    let picked: (PlaceSearch.Pick) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(search.states) { found in
                row(found.name, stateDetail) {
                    search.clear()
                    picked(.state(found))
                }
            }
            ForEach(search.results) { result in
                row(result.name, result.detail) { search.pick(result, in: state, then: picked) }
            }
            if let message = search.message {
                Text(message)
                    .foregroundStyle(Color.note)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
            }
        }
        .padding(5)
        .frame(width: width, alignment: .leading)
        .background(.regularMaterial, in: .rect(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).stroke(.separator) }
        .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
    }

    private func row(_ title: String, _ detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if !detail.isEmpty { Text(detail).note() }
            }
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
        }
        .buttonStyle(RowButtonStyle())
    }
}

/// A full-width list row that lights up under the mouse.
struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration) }

    private struct Row: View {
        let configuration: Configuration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.primary.opacity(configuration.isPressed ? 0.14 : hovering ? 0.08 : 0), in: .rect(cornerRadius: 7))
                .contentShape(.rect)
                .onHover { hovering = $0 }
        }
    }
}

/// Tells where a view is in its window. Toolbar and window content can't measure each other directly.
@MainActor
final class ViewLocator {
    fileprivate weak var view: NSView?

    /// Goes behind the view to locate.
    var marker: some View { Marker(locator: self) }

    /// The middle of the view, measured from the window's left edge.
    var midX: CGFloat? {
        guard let view, view.window != nil else { return nil }
        return view.convert(view.bounds, to: nil).midX
    }

    /// Puts the cursor in the nearest text box. SwiftUI's own focus doesn't reach into the toolbar from the rest of the window.
    func startTyping() {
        var around = view?.superview
        while let current = around {
            if let field = Self.textField(in: current) {
                field.window?.makeFirstResponder(field)
                return
            }
            around = current.superview
        }
    }

    private static func textField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable { return field }
        for child in view.subviews {
            if let field = textField(in: child) { return field }
        }
        return nil
    }

    private struct Marker: NSViewRepresentable {
        let locator: ViewLocator

        func makeNSView(context: Context) -> NSView { NSView() }
        func updateNSView(_ view: NSView, context: Context) { locator.view = view }
    }
}
