import SwiftUI

/// The editable ranking. Order decides which type colors a state.
struct RankingList: View {
    @Environment(TravelStore.self) private var store
    @State private var deleting: StayType?
    @FocusState private var focused: UUID?
    @State private var clicks = OutsideClicks()
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        List {
            Group {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Visit types").text(.heading)
                    Text("If you've done several of these in a state, the map shows the one highest on this list. Drag to change the order.")
                        .note()
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.bottom, 4)
                ForEach(Array(store.data.types.enumerated()), id: \.element.id) { index, type in
                    RankingRow(rank: index + 1, type: type, focused: $focused,
                               moveUp: index == 0 ? nil : { move([index], to: index - 1) },
                               moveDown: index == store.data.types.count - 1 ? nil : { move([index], to: index + 2) },
                               delete: store.data.types.count == 1 ? nil : { delete(type) })
                }
                .onMove(perform: move)

                HStack(spacing: RankingRow.spacing) {
                    Color.clear.frame(width: 14, height: 1)
                    Circle().fill(Color.unvisited).frame(width: RankingRow.badgeSize, height: RankingRow.badgeSize)
                    Text("Not visited").text(.body).foregroundStyle(Color.note)
                }
                .padding(.vertical, 5)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom, alignment: .leading) {
            HStack {
                Button("Add Visit Type", systemImage: "plus") {
                    var id: UUID?
                    store.update("Add Visit Type") { id = $0.addType() }
                    focused = id
                }
                Spacer()
                Button("Help", systemImage: "questionmark.circle") { openWindow(id: HelpView.window) }
                    .labelStyle(.iconOnly)
                    .help("How to use Travel Map")
                SettingsLink { Label("Settings", systemImage: "gearshape").labelStyle(.iconOnly) }
                    .help("Settings")
            }
            .buttonStyle(.borderless)
            .padding(16)
        }
        .sheet(item: $deleting) { DeleteTypeSheet(type: $0) }
        // Clicking the map doesn't end typing by itself, which left a new name showing but not saved.
        .onChange(of: focused) { _, now in now == nil ? clicks.stop() : clicks.watch { store.finishRename() } }
        .onDisappear {
            clicks.stop()
            store.finishRename()
        }
    }

    private func move(_ rows: IndexSet, to offset: Int) {
        store.update("Change Order") { $0.types.move(fromOffsets: rows, toOffset: offset) }
    }

    private func delete(_ type: StayType) {
        if store.data.isInUse(type.id) {
            deleting = type
        } else {
            store.update("Delete Visit Type") { $0.deleteType(type.id, movingTo: nil) }
        }
    }
}

/// Asks what a type's states and places should become before it goes.
private struct DeleteTypeSheet: View {
    let type: StayType

    @Environment(TravelStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var target: UUID?
    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Delete “\(type.name)”?").text(.heading)
            Text("Some of your states or places use it. Choose what they should become.")
                .fixedSize(horizontal: false, vertical: true)
            Picker("Change them to", selection: $target) {
                ForEach(store.data.types.filter { $0.id != type.id }) { other in
                    HStack(spacing: 7) {
                        TypeBadge(type: other)
                        Text(other.name)
                    }
                    .tag(UUID?.some(other.id))
                }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            HStack {
                Spacer()
                Button(sized: "Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(sized: "Delete", role: .destructive) {
                    store.update("Delete Visit Type") { $0.deleteType(type.id, movingTo: target) }
                    dismiss()
                }
                .disabled(target == nil)
            }
        }
        .text(.body)
        .padding(20)
        .frame(width: 340 + textSize.extraWidth)
    }
}

private struct RankingRow: View {
    let rank: Int
    let type: StayType
    var focused: FocusState<UUID?>.Binding
    /// Nil at the top and bottom of the list.
    let moveUp: (() -> Void)?
    let moveDown: (() -> Void)?
    /// Nil for the only type left, which has to stay.
    let delete: (() -> Void)?

    static let badgeSize: CGFloat = 26
    static let spacing: CGFloat = 10

    @Environment(TravelStore.self) private var store
    @State private var name = ""
    @State private var choosingStyle = false

    var body: some View {
        HStack(spacing: Self.spacing) {
            Text("\(rank)")
                .text(.heading)
                .monospacedDigit()
                .foregroundStyle(Color.note)
                .frame(minWidth: 14, alignment: .trailing)
            Button { choosingStyle = true } label: {
                TypeBadge(type: type, size: Self.badgeSize).contentShape(.circle)
            }
            .buttonStyle(.plain)
            .help("Change the icon or color")
            .accessibilityLabel("Icon and color for \(type.name)")
            .popover(isPresented: $choosingStyle, arrowEdge: .trailing) { TypeStylePicker(typeID: type.id) }
            TextField("Name", text: $name)
                .textFieldStyle(.plain)
                // Lists bring their own font, so the chosen size has to be set on the text itself.
                .text(.body)
                .focused(focused, equals: type.id)
                .onSubmit(commit)
                .onChange(of: name) { _, new in
                    if new != type.name {
                        store.renaming = (type.id, new)
                    } else if store.renaming?.type == type.id {
                        store.renaming = nil
                    }
                }
            Menu { options } label: {
                Image(systemName: "ellipsis")
                    .foregroundStyle(Color.note)
                    .frame(width: 24, height: 24)
                    .contentShape(.rect)
            }
                // Not the borderless style, which draws this icon too dark to see on a dark sidebar.
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .frame(width: 24, height: 24)
                .help("Move, change or delete this visit type")
                .accessibilityLabel("Options for \(type.name)")
            Image(systemName: "line.3.horizontal")
                .imageScale(.small)
                .foregroundStyle(Color.note)
                .help("Drag to change the order")
                .accessibilityHidden(true)
        }
        .padding(.vertical, 3)
        .contentShape(.rect)
        .contextMenu { options }
        .onAppear { name = type.name }
        .onChange(of: type.name) { _, new in name = new }
        .onChange(of: focused.wrappedValue) { old, new in
            if old == type.id, new != type.id { commit() }
        }
    }

    @ViewBuilder private var options: some View {
        Button("Move Up", systemImage: "arrow.up") { moveUp?() }.disabled(moveUp == nil)
        Button("Move Down", systemImage: "arrow.down") { moveDown?() }.disabled(moveDown == nil)
        Divider()
        Button("Change Icon or Color…", systemImage: "paintpalette") { choosingStyle = true }
        Divider()
        Button("Delete…", systemImage: "trash", role: .destructive) { delete?() }.disabled(delete == nil)
    }

    private func commit() {
        store.finishRename()
        name = store.data.type(type.id)?.name ?? name
    }
}

/// Ends typing in a name when the mouse is pressed anywhere else in the app.
@MainActor
private final class OutsideClicks {
    private var monitor: Any?

    func watch(_ typingEnded: @escaping @MainActor () -> Void) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
            if !Self.isInTextBeingEdited(event) {
                typingEnded()
                if let window = event.window, (window.firstResponder as? NSTextView)?.isFieldEditor == true { window.makeFirstResponder(nil) }
            }
            return event
        }
    }

    func stop() {
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
    }

    private static func isInTextBeingEdited(_ event: NSEvent) -> Bool {
        var view = event.window?.contentView?.superview?.hitTest(event.locationInWindow)
        while let here = view {
            if (here as? NSTextView)?.isFieldEditor == true || (here as? NSTextField)?.currentEditor() != nil { return true }
            view = here.superview
        }
        return false
    }
}
