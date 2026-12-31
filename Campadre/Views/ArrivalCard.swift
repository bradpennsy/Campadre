import SwiftUI

/// Asks whether they made it to a stop once its day has come. It shows on both sides of the app.
struct ArrivalCard: View {
    @Environment(TripPlanner.self) private var planner

    var body: some View {
        if let (day, trip, more) = planner.due {
            card {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Did you make it to \(planner.title(of: day.stop))?").text(.heading).fixedSize(horizontal: false, vertical: true)
                    Text("Planned for \(day.arrival == planner.today ? "today" : day.text)").note()
                    if more > 0 { Text("Then \(more) more stop\(more == 1 ? "" : "s") to ask about").note() }
                }
                HStack(spacing: 8) {
                    Button(sized: "Yes") { planner.confirm(day, in: trip.id) }.buttonStyle(.borderedProminent)
                    Button(sized: "Not Yet") { planner.askTomorrow(about: day.stop) }.help("Asks again tomorrow")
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

/// Asks what day they reached a stop and what they're doing there, as far as neither is known.
struct ArrivalSheet: View {
    let arrival: TripPlanner.Arrival

    @Environment(TravelStore.self) private var store
    @Environment(TripPlanner.self) private var planner
    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(arrival.days.isEmpty ? "What are you doing at \(planner.title(of: arrival.stop))?" : "What day did you get to \(planner.title(of: arrival.stop))?")
                .text(.title).fixedSize(horizontal: false, vertical: true)
            // Short enough for the smallest window, however many visit types there are.
            CappedHeight(limit: 380) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if arrival.days.isEmpty {
                            ForEach(store.data.types) { type in
                                row { planner.finishArriving(arrival, as: type.id) } label: {
                                    TypeBadge(type: type, size: 20 * textSize.scale)
                                    Text(type.name)
                                }
                            }
                        } else {
                            ForEach(arrival.days, id: \.self) { day in
                                row { planner.arrive(at: arrival.stop, in: arrival.trip, on: day) } label: { Text(name(of: day)) }
                            }
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .padding(.horizontal, -6)
            HStack {
                Spacer()
                Button(sized: "Cancel") { planner.cancelArriving() }.keyboardShortcut(.cancelAction)
            }
        }
        .text(.body)
        .padding(20)
        .frame(width: 340 + textSize.extraWidth)
    }

    private func row(_ action: @escaping () -> Void, @ViewBuilder label: () -> some View) -> some View {
        Button(action: action) {
            HStack(spacing: 8, content: label)
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
        }
        .buttonStyle(RowButtonStyle())
    }

    private func name(of day: CalendarDay) -> String {
        let date = Itinerary.Day.short(day)
        return day == planner.today ? "Today, \(date)" : day.adding(1) == planner.today ? "Yesterday, \(date)" : date
    }
}
