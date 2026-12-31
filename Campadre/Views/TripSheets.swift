import SwiftUI

extension View {
    /// Shows the trip form and the question before deleting a trip.
    func tripSheets(for planner: TripPlanner) -> some View { modifier(TripSheets(planner: planner)) }
}

private struct TripSheets: ViewModifier {
    @Bindable var planner: TripPlanner

    func body(content: Content) -> some View {
        content
            .sheet(item: $planner.form) { TripFormView(form: $0) }
            .sheet(item: Binding(get: { planner.arriving }, set: { if $0 == nil { planner.cancelArriving() } })) { ArrivalSheet(arrival: $0) }
            .sheet(isPresented: $planner.isSettingHome) { AddressSheet.home(in: planner.store) }
            .alert("Delete “\(planner.deleting?.name ?? "")”?", isPresented: Binding(get: { planner.deleting != nil }, set: { if !$0 { planner.deleting = nil } }), presenting: planner.deleting) { trip in
                Button("Cancel", role: .cancel) {}
                Button("Delete Trip", role: .destructive) { planner.delete(trip) }
            } message: { _ in
                Text("The plan and its stops ahead will be removed. Places you've already been stay on your map. You can bring the trip back with Undo until you quit Campadre.")
            }
    }
}

/// Name, rough dates and starting point, for a new trip or one already there.
private struct TripFormView: View {
    @State var form: TripPlanner.TripForm

    @Environment(TripPlanner.self) private var planner
    @Environment(\.dismiss) private var dismiss
    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard
    @State private var finding: Finding?

    private enum Finding: Identifiable {
        case home, start
        var id: Self { self }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(form.trip != nil ? "Edit trip" : form.pins.isEmpty ? "New trip" : "New trip from \(form.pins.count) pins").text(.title)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    Text("Name")
                    TextField("Name", text: $form.name, prompt: Text("Optional")).labelsHidden()
                }
                GridRow {
                    Text("Start date")
                    DayField(title: "Start date", day: Binding(get: { form.start }, set: {
                        form.start = $0
                        if let end = form.end, let start = $0, end < start { form.end = nil }
                    }))
                }
                GridRow {
                    Text("Starting point")
                    startMenu
                }
                GridRow {
                    Text("End date")
                    DayField(title: "End date", day: $form.end, start: (form.pins.last?.departure ?? form.start)?.adding(7) ?? .today, earliest: form.start)
                }
            }
            Text("A rough end date is fine. It shows how many nights you still have to fill, and you can change it anytime.")
                .note()
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(sized: "Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(sized: form.trip == nil ? "Create Trip" : "Save") {
                    planner.save(form)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(form.start == nil)
            }
        }
        .text(.body)
        .padding(20)
        .frame(width: 380 + textSize.extraWidth)
        .sheet(item: $finding) { finding in
            switch finding {
            case .home: AddressSheet.home(in: planner.store)
            case .start:
                AddressSheet(title: "Where does this trip start?", note: "Only this trip starts here. The others still start from home.", chosen: place, save: { form.origin = .place($0) })
            }
        }
    }

    private var place: StartPoint? { if case .place(let place) = form.origin { place } else { nil } }

    private var startMenu: some View {
        let home = planner.store.data.home
        let chosen = form.origin == .firstStop ? "The first stop" : place?.name ?? (home == nil ? "Not set" : "Home")
        return Menu {
            if home != nil {
                choice("Home", nil)
            } else {
                Button("Set Home Address…") {
                    form.origin = nil
                    finding = .home
                }
            }
            if let place { choice(place.name, .place(place)) }
            choice("The First Stop", .firstStop)
            Divider()
            Button("Somewhere Else…") { finding = .start }
        } label: {
            Text(chosen).text(.body)
        }
        .fixedSize(horizontal: place == nil, vertical: true)
        .accessibilityLabel("Starting point: \(chosen)")
    }

    private func choice(_ name: String, _ origin: Trip.Origin?) -> some View {
        Toggle(name, isOn: Binding(get: { form.origin == origin }, set: { _ in form.origin = origin }))
    }
}
