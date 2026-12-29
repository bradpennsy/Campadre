import SwiftUI

/// The right-click menu on the US map: check off visit types without zooming in.
struct StateMenu: View {
    let state: USState
    let open: (USState) -> Void

    @Environment(TravelStore.self) private var store

    var body: some View {
        let pinned = store.data.pinnedTypes(in: state.code)
        // Not a Section: that adds a stray divider above the name.
        Text(state.name)
        ForEach(store.data.types) { type in
            Toggle(isOn: store.mark(type.id, in: state.code)) {
                Label {
                    Text(pinned.contains(type.id) ? "\(type.name) (from a pin)" : type.name)
                } icon: {
                    Image(nsImage: .badge(for: type))
                }
            }
            .disabled(pinned.contains(type.id))
        }
        Divider()
        Button("Open \(state.name)") { open(state) }
    }
}

extension TravelStore {
    /// Whether a state has a type, for checkboxes and menus. Turning it on or off changes only the hand check.
    func mark(_ type: UUID, in state: String) -> Binding<Bool> {
        Binding(get: { self.data.marks(in: state).contains(type) },
                set: { on in
                    self.update("\(on ? "Mark" : "Unmark") \(StateAtlas.shared[state]?.name ?? state)") { $0.setMark(type, in: state, to: on) }
                })
    }
}
