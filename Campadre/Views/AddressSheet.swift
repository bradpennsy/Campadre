import MapKit
import SwiftUI

/// Finds an address and shows it on a map to check before it's kept.
struct AddressSheet: View {
    let title: String
    let note: String
    @State var chosen: StartPoint?
    /// Offered when there is already one to take away.
    var remove: (() -> Void)?
    let save: (StartPoint) -> Void

    @Environment(\.dismiss) private var dismiss
    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard
    @State private var search = PlaceSearch(findsStates: false, most: 5)
    @FocusState private var isTyping: Bool

    private var width: CGFloat { 360 + textSize.extraWidth }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).text(.title)
            TextField("Address", text: $search.query, prompt: Text(chosen == nil ? "Type an address or town" : "Type a different address or town"))
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .focused($isTyping)
                .onSubmit { search.pickFirst(in: nil, then: pick) }
            preview
                .frame(width: width, height: 230 * textSize.scale)
                .overlay(alignment: .top) {
                    if search.isShowingResults { SearchResults(search: search, state: nil, width: width, picked: pick) }
                }
            Text(note).note().fixedSize(horizontal: false, vertical: true)
            HStack {
                if let remove {
                    Button(sized: "Remove", role: .destructive) {
                        remove()
                        dismiss()
                    }
                }
                Spacer()
                Button(sized: "Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(sized: "Save") {
                    if let chosen { save(chosen) }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                // While something is typed, Return picks the first result instead.
                .disabled(chosen == nil || !search.query.isEmpty)
            }
        }
        .text(.body)
        .frame(width: width)
        .padding(20)
        .onAppear { isTyping = true }
        .task(id: search.query) { await search.run(in: nil) }
    }

    @ViewBuilder private var preview: some View {
        if let chosen {
            VStack(alignment: .leading, spacing: 8) {
                Label(chosen.label, systemImage: "mappin.and.ellipse").lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Map(position: .constant(.region(MKCoordinateRegion(center: chosen.coordinate, latitudinalMeters: 1500, longitudinalMeters: 1500))), interactionModes: []) {
                    Marker(chosen.name, coordinate: chosen.coordinate)
                }
                .clipShape(.rect(cornerRadius: 10))
                .accessibilityLabel("Map of \(chosen.label)")
            }
        } else {
            RoundedRectangle(cornerRadius: 10).fill(.quaternary.opacity(0.6)).overlay {
                Text("Pick it from the list, and you'll see it on a map here.")
                    .note()
                    .multilineTextAlignment(.center)
                    .padding(30)
            }
        }
    }

    private func pick(_ pick: PlaceSearch.Pick) {
        if case .place(let place) = pick { chosen = StartPoint(place) }
    }
}

extension AddressSheet {
    /// For the address that trips start from.
    static func home(in store: TravelStore) -> AddressSheet {
        AddressSheet(title: "Home address",
                     note: "Trips start here unless you choose somewhere else for one. If your address doesn't come up, your town works too.\n\nIt's saved on this Mac and in your backups. Apple Maps is used to find it and to work out drives.",
                     chosen: store.data.home,
                     remove: store.data.home == nil ? nil : { store.update("Remove Home Address") { $0.setHome(nil) } },
                     save: { home in store.update("Set Home Address") { $0.setHome(home) } })
    }
}
