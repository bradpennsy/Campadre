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
            .alert("Delete “\(planner.deleting?.name ?? "")”?", isPresented: Binding(get: { planner.deleting != nil }, set: { if !$0 { planner.deleting = nil } }), presenting: planner.deleting) { trip in
                Button("Cancel", role: .cancel) {}
                Button("Delete Trip", role: .destructive) { planner.delete(trip) }
            } message: { _ in
                Text("The plan and its stops ahead will be removed. Places you've already been stay on your map. You can bring the trip back with Undo until you quit Campadre.")
            }
    }
}

/// Name and rough dates, for a new trip or one already there.
private struct TripFormView: View {
    @State var form: TripPlanner.TripForm

    @Environment(TripPlanner.self) private var planner
    @Environment(\.dismiss) private var dismiss
    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(form.trip != nil ? "Name and dates" : form.pins.isEmpty ? "New trip" : "New trip from \(form.pins.count) pins").text(.title)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    Text("Name")
                    TextField("Name", text: $form.name, prompt: Text("Optional")).labelsHidden()
                }
                GridRow {
                    Text("Starts")
                    DayField(title: "Starts", day: Binding(get: { form.start }, set: {
                        form.start = $0
                        if let end = form.end, let start = $0, end < start { form.end = nil }
                    }))
                }
                GridRow {
                    Text("Ends about")
                    DayField(title: "Ends about", day: $form.end, start: (form.pins.last?.departure ?? form.start)?.adding(7) ?? .today, earliest: form.start)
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
    }
}
