import SwiftUI

/// The trip in the sidebar: its stops in order, with the drives and free nights between them.
struct TripList: View {
    @Environment(TravelStore.self) private var store
    @Environment(TripPlanner.self) private var planner
    @AppStorage(PreferenceKey.longDrive) private var longDrive = PreferenceKey.usualLongDrive
    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard

    /// One line of the list. Only stops can be picked and dragged.
    private enum Line: Identifiable {
        /// Nil when home isn't set yet.
        case start(StartPoint?)
        case stop(Itinerary.Day)
        case missed(Int, before: UUID)
        case free(Int, before: UUID?)
        case over(Int, before: UUID?)
        case drive(from: any Spot, to: Itinerary.Day)

        var id: String {
            switch self {
            case .start: "start"
            case .stop(let day): "\(day.id)"
            case .missed(_, let stop): "missed \(stop)"
            case .free(_, let stop): "free \(stop?.uuidString ?? "end")"
            case .over(_, let stop): "over \(stop?.uuidString ?? "end")"
            case .drive(_, let to): "drive \(to.id)"
            }
        }

        var isStop: Bool { if case .stop = self { true } else { false } }
    }

    var body: some View {
        if let trip = planner.trip, let plan = planner.plan {
            list(trip, plan)
        } else {
            welcome
        }
    }

    // MARK: No trips yet

    private var welcome: some View {
        VStack(spacing: 0) {
            // A list, like the trip itself. The sidebar draws nothing at all without something that scrolls.
            List {
                welcomeText.listRowSeparator(.hidden).listRowInsets(EdgeInsets())
            }
            .listStyle(.sidebar)
            SidebarFooter(title: "", add: nil)
        }
    }

    private var welcomeText: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Plan a trip").text(.title)
            Text("Set rough dates, add the places you want to see, and Campadre works out the days and the drives.")
                .text(.body)
            let pins = store.data.looseRun
            if let first = pins.first?.arrival, let last = pins.last.flatMap({ $0.departure ?? $0.arrival }) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("You have \(pins.count) pins in a row, from \(Itinerary.Day.short(first)) to \(Itinerary.Day.short(last)). Start a trip with them, then add what's ahead.")
                        .text(.body)
                    Button(sized: "Start from These Pins") { planner.newTrip(from: pins) }.buttonStyle(.borderedProminent)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 10))
            }
            Button(sized: "New Trip…") { planner.newTrip() }.buttonStyle(.bordered)
        }
        // Sidebars keep text to one line unless told otherwise.
        .lineLimit(nil)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: A trip

    private func list(_ trip: Trip, _ plan: Itinerary) -> some View {
        let lines = lines(trip, plan)
        return VStack(spacing: 0) {
            List {
                Group {
                    header(trip, plan)
                    ForEach(lines) { line in
                        row(line)
                            .moveDisabled(!canDrag(line))
                    }
                    .onMove { rows, offset in
                        // The list also counts the lines between stops.
                        func stops(before row: Int) -> Int { lines.prefix(row).count(where: \.isStop) }
                        store.update("Change Order") { $0.moveStops(in: trip.id, from: IndexSet(rows.map(stops)), to: stops(before: offset)) }
                    }
                    if plan.days.isEmpty {
                        Text("Click Add a Stop, then click the map or search for a place.").note().lineLimit(nil).padding(.top, 4)
                    }
                    if !trip.maybe.isEmpty { maybe(trip) }
                }
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            }
            .listStyle(.sidebar)
            .environment(\.defaultMinListRowHeight, 8)
            SidebarFooter(title: "Add a Stop") { planner.place() }
        }
    }

    private func canDrag(_ line: Line) -> Bool { if case .stop(let day) = line { !day.stop.isMade } else { false } }

    private func lines(_ trip: Trip, _ plan: Itinerary) -> [Line] {
        let start = planner.start
        var lines: [Line] = start != nil || (store.data.home == nil && trip.origin == nil) ? [.start(start)] : []
        for (i, day) in plan.days.enumerated() {
            if day.missed > 0 { lines.append(.missed(day.missed, before: day.id)) }
            if day.free > 0 { lines.append(.free(day.free, before: day.id)) }
            if day.over > 0 { lines.append(.over(day.over, before: day.id)) }
            if let from: any Spot = i > 0 ? plan.days[i - 1].stop : start { lines.append(.drive(from: from, to: day)) }
            lines.append(.stop(day))
        }
        if let free = plan.freeAtEnd, free > 0, !plan.days.isEmpty { lines.append(.free(free, before: nil)) }
        if plan.overAtEnd > 0 { lines.append(.over(plan.overAtEnd, before: nil)) }
        return lines
    }

    private func header(_ trip: Trip, _ plan: Itinerary) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Menu {
                ForEach(store.data.trips.sorted { $0.start > $1.start }) { other in
                    Toggle(other.name, isOn: Binding(get: { other.id == trip.id }, set: { _ in planner.show(other.id) }))
                }
                Divider()
                Button("New Trip…", systemImage: "plus") { planner.newTrip() }
                if !store.data.looseRun.isEmpty {
                    Button("New Trip from \(store.data.looseRun.count) Pins…", systemImage: "mappin.and.ellipse") { planner.newTrip(from: store.data.looseRun) }
                }
                Divider()
                Button("Edit Trip…", systemImage: "pencil") { planner.editTrip() }
                Button("Delete Trip…", systemImage: "trash", role: .destructive) { planner.deleting = trip }
            } label: {
                HStack(spacing: 5) {
                    Text(trip.name).text(.title).lineLimit(2)
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.note)
                }
                .contentShape(.rect)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .help("Switch trips, or change this one")
            .accessibilityLabel("\(trip.name), trip options")
            Text(trip.end.map { "\(Itinerary.Day.short(trip.start)) to about \(Itinerary.Day.short($0))" } ?? "Starts \(Itinerary.Day.short(trip.start))").note()
            summary(plan).padding(.top, 3)
        }
        .padding(.bottom, 10)
    }

    @ViewBuilder private func summary(_ plan: Itinerary) -> some View {
        let over = plan.days.map(\.over).reduce(plan.overAtEnd, +)
        if over > 0 {
            Label("\(Itinerary.Day.nights(over)) too many", systemImage: "exclamationmark.triangle.fill")
                .labelStyle(WarningLabel())
                .text(.heading)
        } else if let free = plan.free {
            Text(free == 0 ? "No nights free" : "\(Itinerary.Day.nights(free)) free").text(.heading)
        } else {
            Button(sized: "Add an End Date…") { planner.editTrip() }.help("Then you'll see how many nights are still free")
        }
    }

    @ViewBuilder private func row(_ line: Line) -> some View {
        switch line {
        case .start(let start?):
            TripLine {
                Image(systemName: start.icon(home: store.data.home)).font(.system(size: 14 * textSize.scale)).foregroundStyle(Color.note)
            } content: {
                Text(planner.title(of: start)).text(.body).lineLimit(2)
                Spacer(minLength: 8)
                Button(sized: "Change…") { planner.editTrip() }
                    .controlSize(.small)
                    .help("Start this trip from somewhere else")
                    .accessibilityLabel("Change where this trip starts")
            }
            .padding(.vertical, 3)
        case .start(nil):
            TripLine {
                Image(systemName: "house").font(.system(size: 14 * textSize.scale)).foregroundStyle(Color.note)
            } content: {
                Button(sized: "Set Home Address…") { planner.isSettingHome = true }
                    .controlSize(.small)
                    .help("Then the drive to your first stop counts too")
            }
            .padding(.vertical, 3)
        case .stop(let day): StopRow(day: day)
        case .missed(let nights, _): TripLine { hole } content: { Text("\(Itinerary.Day.nights(nights)) with no stop").note() }
        case .free(let nights, _): TripLine { hole } content: { Text("\(Itinerary.Day.nights(nights)) free").note() }
        case .over(let nights, let stop):
            TripLine {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            } content: {
                Text(stop == nil ? "\(Itinerary.Day.nights(nights)) past your end date" : "\(Itinerary.Day.nights(nights)) too many before this booking")
                    .text(.note)
                    .lineLimit(nil)
            }
        case .drive(let from, let to): drive(from, to)
        }
    }

    private var hole: some View {
        Circle().stroke(Color.note, style: StrokeStyle(lineWidth: 1.2, dash: [2, 2.5])).frame(width: 12, height: 12)
    }

    private func drive(_ from: any Spot, _ to: Itinerary.Day) -> some View {
        let drive = planner.drives.drive(from: from, to: to.stop)
        let isLong = !to.stop.isMade && drive.map { $0.hours > Double(longDrive) } ?? false
        return TripLine {
            Rectangle().fill(.tertiary).frame(width: 2, height: 24 * textSize.scale)
        } content: {
            if isLong { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).padding(.trailing, 6).accessibilityLabel("Long drive") }
            Text(drive?.text ?? (planner.drives.isImpossible(from: from, to: to.stop) ? "No road between these"
                : planner.drives.isOffline ? "Drive time needs internet" : "Finding the drive…"))
                .note()
            if isLong, let drive, let halfway = drive.halfway {
                Spacer(minLength: 8)
                Button(sized: "Add a Stop") { planner.place(between: .init(from: from, to: to.stop, halfway: halfway)) }
                    .controlSize(.small)
                    .help("Find somewhere to stay along the way")
            }
        }
    }

    // MARK: Maybe

    @ViewBuilder private func maybe(_ trip: Trip) -> some View {
        Divider().padding(.vertical, 12)
        Text("Maybe").text(.heading).padding(.bottom, 4)
        ForEach(trip.maybe) { stop in
            TripLine {
                Image(systemName: "star").foregroundStyle(Color.note)
            } content: {
                Text(planner.title(of: stop)).text(.body).lineLimit(2)
                Spacer(minLength: 8)
                Text(Itinerary.Day.nights(stop.nights)).note()
            }
            .padding(.vertical, 4)
            .modifier(Pickable(stop: stop, label: "\(planner.title(of: stop)), maybe"))
            .contextMenu {
                Button("Add to Trip", systemImage: "plus") { planner.fitIn(stop) }
                Button("Remove", systemImage: "trash", role: .destructive) { planner.remove(stop) }
            }
        }
    }
}

/// A stop in the list, with − and + for its nights while it's picked.
private struct StopRow: View {
    let day: Itinerary.Day

    @Environment(TravelStore.self) private var store
    @Environment(TripPlanner.self) private var planner
    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard

    var body: some View {
        let stop = day.stop, isTonight = day.isTonight(planner.today), isPicked = planner.selection == stop.id && planner.draft == nil
        TripLine {
            StopBadge(stop: stop, type: stop.typeID.flatMap(store.data.type), size: 28)
        } content: {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(planner.title(of: stop)).text(isTonight ? .heading : .body).lineLimit(2)
                    if stop.isMade, !isTonight { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.note) }
                }
                HStack(spacing: 5) {
                    Text(day.text)
                    if stop.booked != nil, !stop.isMade { Label("Booked", systemImage: "lock.fill").labelStyle(CloseLabel()) }
                }
                .note()
                .lineLimit(1)
            }
            Spacer(minLength: 8)
            if isPicked, planner.canChangeNights(of: day) {
                NightsStepper(nights: stop.nights, name: planner.title(of: stop)) { planner.setNights($0, of: stop.id) }
            } else if isTonight {
                Text("Tonight").text(.note).fontWeight(.semibold)
                    .fixedSize()
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Color.accentColor.opacity(0.2), in: .capsule)
            }
        }
        .padding(.vertical, 5)
        .modifier(Pickable(stop: stop, label: [planner.title(of: stop), day.text, isTonight ? "tonight" : stop.isMade ? "visited" : stop.booked != nil ? "booked" : "planned"].joined(separator: ", ")))
        .contextMenu {
            if !stop.isMade {
                Button("Move Up", systemImage: "arrow.up") { planner.move(stop.id, by: -1) }.disabled(!planner.canMove(stop.id, by: -1))
                Button("Move Down", systemImage: "arrow.down") { planner.move(stop.id, by: 1) }.disabled(!planner.canMove(stop.id, by: 1))
                Divider()
                Button("Move to Maybe", systemImage: "star") { if let trip = planner.trip { planner.setAside(stop, in: trip.id) } }
            }
            Button("Remove from Trip", systemImage: "trash", role: .destructive) { planner.remove(stop) }
        }
    }
}

/// Lets a line in the list be picked with a click. A button would stop it from being dragged.
private struct Pickable: ViewModifier {
    let stop: Stop
    let label: String

    @Environment(TripPlanner.self) private var planner

    func body(content: Content) -> some View {
        let isPicked = planner.selection == stop.id && planner.draft == nil
        content
            .padding(.horizontal, 6)
            .background(.primary.opacity(isPicked ? 0.08 : 0), in: .rect(cornerRadius: 8))
            .contentShape(.rect)
            .onTapGesture { planner.select(isPicked ? nil : stop.id) }
            .padding(.horizontal, -6)
            .accessibilityElement(children: isPicked ? .contain : .ignore)
            .accessibilityLabel(label)
            .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { planner.select(isPicked ? nil : stop.id) }
    }
}

/// Lines up what's on the trip's line with the words beside it.
struct TripLine<Mark: View, Content: View>: View {
    @ViewBuilder let mark: Mark
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 10) {
            mark.frame(width: 30).accessibilityHidden(true)
            HStack(spacing: 0) { content }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 2)
    }
}

/// A visit type's icon: filled in once they've been there, and outlined while it is only planned.
struct StopBadge: View {
    let stop: Stop
    /// Passed in, because pins on a map don't get what the views around it share.
    let type: StayType?
    let size: CGFloat

    var body: some View {
        if stop.isMade {
            TypeBadge(type: type, size: size)
        } else {
            let color = type.map { Color.line($0.colorHex) } ?? Color.note
            Circle()
                .fill(Color(nsColor: .windowBackgroundColor))
                .stroke(color, style: StrokeStyle(lineWidth: 2, dash: [3.5, 2.5]))
                .frame(width: size - 2, height: size - 2)
                .overlay {
                    Image(systemName: type?.icon ?? "mappin").resizable().scaledToFit()
                        .fontWeight(.semibold)
                        .foregroundStyle(color)
                        .frame(width: size * 0.5, height: size * 0.5)
                }
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }
}

/// Minus and plus for how many nights to stay.
struct NightsStepper: View {
    let nights: Int
    let name: String
    let change: (Int) -> Void

    var body: some View {
        HStack(spacing: 0) {
            button("minus", "One night less at \(name)") { change(nights - 1) }.disabled(nights == 0)
            Divider().frame(height: 14)
            button("plus", "One more night at \(name)") { change(nights + 1) }
        }
        .buttonStyle(.plain)
        .background(.quaternary, in: .rect(cornerRadius: 6))
    }

    private func button(_ icon: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold)).frame(width: 27, height: 24).contentShape(.rect)
        }
        .help(help)
        .accessibilityLabel(help)
    }
}

/// An icon close to its word, for small print.
struct CloseLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon.imageScale(.small)
            configuration.title
        }
    }
}

struct WarningLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.foregroundStyle(.orange)
            configuration.title
        }
    }
}
