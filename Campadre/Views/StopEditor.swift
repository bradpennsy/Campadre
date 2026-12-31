import SwiftUI

/// Details for a stop. A new one is added with a button; changes to the others count right away and can be undone.
struct StopEditor: View {
    let open: (Place) -> Void

    @Environment(TravelStore.self) private var store
    @Environment(TripPlanner.self) private var planner
    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard

    var body: some View {
        if let draft = planner.draft {
            planned(Binding(get: { planner.draft ?? draft }, set: { if planner.draft?.id == $0.id { planner.draft = $0 } }), isNew: true)
        } else if let day = planner.plan?.days.first(where: { $0.id == planner.selection }), day.stop.isMade {
            made(day)
        } else if let stop = planner.selected {
            planned(Binding(get: { planner.selected ?? stop }, set: change), isNew: false)
        }
    }

    private func change(_ new: Stop) {
        guard let trip = planner.trip, let old = planner.selected, old.id == new.id, old != new else { return }
        let (name, key) = Self.describe(old, new)
        store.update(name, merging: "\(key) \(new.id)") { $0.changeStop(new.id, in: trip.id) { $0 = new } }
    }

    /// Names a change for the Edit menu. Those in a row to the same thing are undone together.
    private static func describe(_ old: Stop, _ new: Stop) -> (name: String, key: String) {
        if old.nights != new.nights { return ("Change Nights", "nights") }
        if old.typeID != new.typeID { return ("Change Visit Type", "type") }
        if old.booked != new.booked { return ("Change Booking", "booking") }
        return ("Typing", old.name != new.name ? "name" : old.notes != new.notes ? "notes" : old.checkIn != new.checkIn ? "check-in" : "confirmation")
    }

    // MARK: Still ahead

    private func planned(_ stop: Binding<Stop>, isNew: Bool) -> some View {
        let isMaybe = !isNew && planner.trip?.maybe.contains { $0.id == stop.wrappedValue.id } ?? false
        let day = isNew ? planner.draftDay : planner.plan?.days.first { $0.id == stop.wrappedValue.id }
        let isPast = isNew && planner.past != nil
        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(isNew ? "Add a stop" : isMaybe ? "Maybe" : "Stop").text(.heading)
                        if let day { Text(day.text).note() }
                        if isNew {
                            Text("Not the right spot? Click the map again, or drag the icon.").note().fixedSize(horizontal: false, vertical: true)
                        } else {
                            Button(sized: "Move on Map", systemImage: "mappin.and.ellipse") { planner.isMoving = true }
                                .disabled(planner.isMoving)
                                .help("Then click the right spot. You can also drag its icon.")
                                .padding(.top, 2)
                        }
                    }

                    if !isNew, day != nil, let trip = planner.trip, trip.start <= planner.today || trip.madeCount > 0 {
                        Button(sized: "I'm Here Now", systemImage: "checkmark.circle") { planner.arrive(at: stop.wrappedValue, in: trip.id, on: planner.today) }
                            .help("Puts it on your map as visited, from today")
                    }

                    PanelField("Name") {
                        TextField("Name", text: stop.name, prompt: Text("Optional")).labelsHidden()
                    }

                    if !isMaybe, !isPast, let trip = planner.trip { order(stop.wrappedValue, in: trip, isNew: isNew) }

                    PanelField("How long?") {
                        StayLength(nights: stop.wrappedValue.nights, name: planner.title(of: stop.wrappedValue), arrival: day?.arrival, arrive: isPast ? { planner.past?.arrival = $0 } : nil) {
                            stop.wrappedValue.nights = max(0, $0)
                        }
                    }

                    if !isMaybe, !isPast { booking(stop, planned: day?.arrival, over: isNew ? 0 : day?.over ?? 0) }

                    let question = isPast ? "What did you do there?" : "What will you do there?"
                    PanelField(question) {
                        Picker(question, selection: stop.typeID) {
                            if !isPast { Text("Not decided yet").tag(UUID?.none) }
                            ForEach(store.data.types) { type in
                                HStack(spacing: 7) {
                                    TypeBadge(type: type, size: 18 * textSize.scale)
                                    Text(type.name)
                                }
                                .tag(UUID?.some(type.id))
                            }
                        }
                        .pickerStyle(.radioGroup)
                        .labelsHidden()
                    }

                    PanelField("Notes") {
                        TextEditor(text: stop.notes)
                            .text(.body)
                            .frame(height: 90)
                            .padding(4)
                            .scrollContentBackground(.hidden)
                            .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 6))
                            .overlay { RoundedRectangle(cornerRadius: 6).stroke(.separator) }
                            .accessibilityLabel("Notes")
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()
            if isNew { newButtons(isPast: isPast) } else { savedButtons(stop.wrappedValue, isMaybe: isMaybe) }
        }
    }

    /// Which stop it comes after, to put it anywhere without dragging.
    @ViewBuilder private func order(_ stop: Stop, in trip: Trip, isNew: Bool) -> some View {
        let others = trip.anchors.filter { $0.id != stop.id }
        if others.count + (trip.madeCount == 0 ? 1 : 0) > 1 {
            let before = trip.stops.firstIndex { $0.id == stop.id }.flatMap { $0 > 0 ? trip.stops[$0 - 1].id : nil }
            PanelField("Comes after") {
                Picker("Comes after", selection: Binding(get: { isNew ? planner.draftAnchor : before }, set: { if isNew { planner.draftAnchor = $0 } else { planner.move(stop.id, after: $0) } })) {
                    if trip.madeCount == 0 { Text(planner.start.map(planner.title) ?? "The start of the trip").tag(UUID?.none) }
                    ForEach(others) { Text(planner.title(of: $0)).tag(UUID?.some($0.id)) }
                }
                .labelsHidden()
            }
        }
    }

    private func booking(_ stop: Binding<Stop>, planned: CalendarDay?, over: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("It's booked", isOn: Binding(get: { stop.wrappedValue.booked != nil }, set: { stop.wrappedValue.booked = $0 ? planned ?? .today : nil }))
            if stop.wrappedValue.booked != nil {
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                    GridRow {
                        Text("Arriving")
                        DayField(title: "Arriving", day: Binding(get: { stop.wrappedValue.booked }, set: { stop.wrappedValue.booked = $0 }))
                    }
                    GridRow {
                        Text("Check-in")
                        TextField("Check-in", text: stop.checkIn, prompt: Text("Such as 3 PM")).labelsHidden()
                    }
                    GridRow {
                        Text("Confirmation")
                        TextField("Confirmation number", text: stop.confirmation, prompt: Text("Number")).labelsHidden()
                    }
                }
                Text(over > 0 ? "The stops before it run \(Itinerary.Day.nights(over)) past this day. Shorten one, or change the booking."
                     : "This date stays put when the rest of the trip changes.")
                    .note()
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func newButtons(isPast: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if !planner.canSaveDraft { Text("Choose what you did there, then click Add Stop.").text(.note) }
            HStack {
                Button(sized: "Cancel") { planner.dropDraft() }.keyboardShortcut(.cancelAction)
                Spacer()
                if !isPast { Button(sized: "Add to Maybe") { planner.saveDraft(asMaybe: true) }.help("Keep it for later without fitting it in") }
                Button(sized: "Add Stop") { planner.saveDraft() }.keyboardShortcut(.defaultAction).disabled(!planner.canSaveDraft)
            }
        }
        .padding(12)
    }

    private func savedButtons(_ stop: Stop, isMaybe: Bool) -> some View {
        HStack {
            Button(sized: "Remove", role: .destructive) { planner.remove(stop) }
            Spacer()
            if isMaybe {
                Button(sized: "Add to Trip") { planner.fitIn(stop) }
            } else {
                Button(sized: "Move to Maybe") { if let trip = planner.trip { planner.setAside(stop, in: trip.id) } }
                    .help("Takes it out of the trip but keeps it for later")
            }
            // While a stop is being moved, Escape stops that first.
            Button(sized: "Done") { planner.select(nil) }.keyboardShortcut(planner.isMoving ? nil : .cancelAction)
        }
        .padding(12)
    }

    // MARK: Already there

    private func made(_ day: Itinerary.Day) -> some View {
        let stop = day.stop, type = stop.typeID.flatMap(store.data.type), pin = store.data.places.first { $0.id == stop.placeID }
        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(planner.title(of: stop)).text(.heading).fixedSize(horizontal: false, vertical: true)
                        Text(day.text).note()
                    }
                    HStack(spacing: 7) {
                        TypeBadge(type: type, size: 18 * textSize.scale)
                        Text(type?.name ?? "Visited")
                    }
                    if planner.canChangeNights(of: day), pin?.arrival != nil {
                        PanelField("How long?") {
                            StayLength(nights: stop.nights, name: planner.title(of: stop), arrival: day.arrival) { planner.setNights($0, of: stop.id) }
                        }
                    }
                    if stop.booked != nil, !(stop.confirmation + stop.checkIn).isEmpty {
                        PanelField("Booking") { Text([stop.checkIn, stop.confirmation].filter { !$0.isEmpty }.joined(separator: ", ")).textSelection(.enabled) }
                    }
                    if !stop.notes.isEmpty { PanelField("Notes") { Text(stop.notes).textSelection(.enabled) } }
                    if let pin {
                        VStack(alignment: .leading, spacing: 6) {
                            Button(sized: "Open Its Pin", systemImage: "mappin.and.ellipse") { open(pin) }
                            Text("There you can change its name and dates, and add photos.").note().fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                Spacer()
                Button(sized: "Done") { planner.select(nil) }.keyboardShortcut(.cancelAction)
            }
            .padding(12)
        }
    }
}

/// How many nights, or the day they leave, whichever is easier to say.
private struct StayLength: View {
    let nights: Int
    let name: String
    /// Nil while it has no days yet.
    let arrival: CalendarDay?
    /// Set when the first day can be changed too.
    var arrive: ((CalendarDay) -> Void)?
    let change: (Int) -> Void

    @Environment(TripPlanner.self) private var planner

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                NightsStepper(nights: nights, name: name, change: change)
                Text(nights == 0 ? "No overnight" : Itinerary.Day.nights(nights))
            }
            if let arrival {
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                    if let arrive {
                        GridRow {
                            Text("Arrived")
                            DayField(title: "Arrived", day: Binding(get: { arrival }, set: { if let day = $0 { arrive(day) } }), latest: planner.today, canClear: false)
                        }
                    }
                    GridRow {
                        let title = arrive == nil ? "Leaving" : "Left"
                        Text(title)
                        DayField(title: title, day: Binding(get: { arrival.adding(nights) }, set: { if let day = $0 { change(arrival.days(until: day)) } }), earliest: arrival, canClear: false)
                    }
                }
            }
        }
    }
}

/// A small label with what it's for underneath.
struct PanelField<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).note()
            content
        }
    }
}
