import SwiftUI

/// Asks whether they made it to a stop once its day has come. It shows on both sides of the app.
struct ArrivalCard: View {
    @Environment(TravelStore.self) private var store
    @Environment(TripPlanner.self) private var planner
    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard

    var body: some View {
        if let arriving = planner.arriving {
            card {
                Text("What are you doing at \(planner.title(of: arriving.stop))?").text(.heading).fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(store.data.types) { type in
                        Button { planner.finishArriving(arriving, as: type.id) } label: {
                            HStack(spacing: 8) {
                                TypeBadge(type: type, size: 20 * textSize.scale)
                                Text(type.name)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 5)
                        }
                        .buttonStyle(RowButtonStyle())
                    }
                }
                .padding(.horizontal, -6)
                Button(sized: "Cancel") { planner.cancelArriving() }
            }
        } else if let (day, trip, more) = planner.due {
            card {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Did you make it to \(planner.title(of: day.stop))?").text(.heading).fixedSize(horizontal: false, vertical: true)
                    Text("Planned for \(day.arrival == planner.today ? "today" : day.text)").note()
                    if more > 0 { Text("Then \(more) more stop\(more == 1 ? "" : "s") to ask about").note() }
                }
                HStack(spacing: 8) {
                    Button(sized: "Yes") { planner.arrive(at: day.stop, in: trip.id) }.buttonStyle(.borderedProminent)
                    Button(sized: "Not Yet") { planner.askTomorrow(about: day.id) }.help("Asks again tomorrow")
                    Button(sized: "Skipped It") { planner.setAside(day.stop, in: trip.id) }.help("Moves it to Maybe")
                }
            }
        }
    }

    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .text(.body)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.accentColor.opacity(0.13), in: .rect(cornerRadius: 10))
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
    }
}
