import SwiftUI

/// The trip in the sidebar: its stops in order, with the drives and free nights between them.
struct TripList: View {
    @Environment(TravelStore.self) private var store
    @Environment(TripPlanner.self) private var planner
    @AppStorage(PreferenceKey.longDrive) private var longDrive = PreferenceKey.usualLongDrive
    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard
    @FocusState private var hasKeyboard: Bool

    /// One line of the list. Only stops can be picked and dragged.
    private enum Line: Identifiable {
        /// Nil when home isn't set yet.
        case start(StartPoint?)
        case stop(Itinerary.Day)
        /// Nights that went by without a stop, with where one for them would go.
        case missed(Int, before: UUID?, from: CalendarDay, gap: TripPlanner.Gap?)
        /// A pin from those days that the trip doesn't have.
        case loose(Place)
        case free(Int, before: UUID?, gap: TripPlanner.Gap?)
        case over(Int, before: UUID?)
        /// Whether to offer a stop on it when it's long. Free nights beside it already do.
        case drive(from: any Spot, to: Itinerary.Day, offersStop: Bool)

        var id: String {
            switch self {
            case .start: "start"
            case .stop(let day): "\(day.id)"
            case .missed(_, let stop, _, _): "missed \(stop?.uuidString ?? "end")"
            case .loose(let pin): "loose \(pin.id)"
            case .free(_, let stop, _): "free \(stop?.uuidString ?? "end")"
            case .over(_, let stop): "over \(stop?.uuidString ?? "end")"
            case .drive(_, let to, _): "drive \(to.id)"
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
            // Above the list, so it stays put when a long trip opens partway down.
            header(trip, plan)
            ScrollViewReader { scroller in
                List {
                    Group {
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
                .focused($hasKeyboard)
                // The list would use the arrow keys up on itself before they became a move command.
                .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                    planner.step(press.key == .upArrow ? -1 : 1)
                    return .handled
                }
                .onDeleteCommand { planner.removeSelected() }
                .onChange(of: trip.id, initial: true) { showCurrent(plan, scroller) }
                .onChange(of: planner.selection) {
                    if let stop = planner.selection { scroller.scrollTo("\(stop)") }
                }
                .onChange(of: planner.revealed) {
                    if let stop = planner.revealed { scroller.scrollTo("\(stop)") }
                    planner.revealed = nil
                }
            }
            SidebarFooter(title: "Add a Stop") { planner.place() }
        }
    }

    /// Opens a trip under way at tonight's stop or the next one, instead of at stops from weeks ago.
    private func showCurrent(_ plan: Itinerary, _ scroller: ScrollViewProxy) {
        guard plan.days.contains(where: \.stop.isMade), let current = planner.current else { return }
        // The list has no lines to scroll to until it has been laid out.
        Task { scroller.scrollTo("\(current)", anchor: .center) }
    }

    private func canDrag(_ line: Line) -> Bool { if case .stop(let day) = line { !day.stop.isMade } else { false } }

    private func lines(_ trip: Trip, _ plan: Itinerary) -> [Line] {
        let start = planner.start
        var lines: [Line] = start != nil || (store.data.home == nil && trip.origin == nil) ? [.start(start)] : []
        let loose = planner.looseStays
        var left = trip.start
        for (i, day) in plan.days.enumerated() {
            let from: (any Spot)? = i > 0 ? plan.days[i - 1].stop : start
            let gap = from.map { TripPlanner.Gap(from: $0, to: day.stop, halfway: longDrive(from: $0, to: day)?.halfway) }
            if day.missed > 0 { lines.append(.missed(day.missed, before: day.id, from: left, gap: gap)) }
            lines += loose.filter { $0.next == day.id }.map { .loose($0.pin) }
            if day.free > 0 { lines.append(.free(day.free, before: day.id, gap: gap)) }
            if day.over > 0 { lines.append(.over(day.over, before: day.id)) }
            if let from { lines.append(.drive(from: from, to: day, offersStop: day.free == 0)) }
            lines.append(.stop(day))
            left = day.departure
        }
        if plan.missedAtEnd > 0 { lines.append(.missed(plan.missedAtEnd, before: nil, from: left, gap: nil)) }
        lines += loose.filter { $0.next == nil }.map { .loose($0.pin) }
        if let free = plan.freeAtEnd, free > 0, !plan.days.isEmpty { lines.append(.free(free, before: nil, gap: nil)) }
        if plan.overAtEnd > 0 { lines.append(.over(plan.overAtEnd, before: nil)) }
        return lines
    }

    private func header(_ trip: Trip, _ plan: Itinerary) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Menu {
                ForEach(store.data.trips.sorted { $0.start > $1.start }) { other in
                    Toggle("\(other.name), \(other.start.date.formatted(.dateTime.month(.abbreviated).year()))", isOn: Binding(get: { other.id == trip.id }, set: { _ in planner.show(other.id) }))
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
            Text(dates(trip)).note()
            summary(plan).padding(.top, 3)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "Apr 3 to about Apr 20, 2027", with the first year only when it's another one.
    private func dates(_ trip: Trip) -> String {
        guard let end = trip.end else { return "Starts \(Itinerary.Day.full(trip.start))" }
        return "\(trip.start.year == end.year ? Itinerary.Day.short(trip.start) : Itinerary.Day.full(trip.start)) to about \(Itinerary.Day.full(end))"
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
        case .missed(let nights, let next, let from, let gap):
            TripLine { hole } content: {
                Text("\(Itinerary.Day.nights(nights)) with no stop").note()
                addButton(between: gap, or: "Add a stop for \(Itinerary.Day.nights(nights)) that went by") { planner.place(before: next, between: gap, past: .init(arrival: from, nights: nights)) }
                    .help("Say where you stayed")
            }
        case .loose(let pin):
            TripLine {
                TypeBadge(type: store.data.type(pin.typeID), size: 20)
            } content: {
                Text("\(planner.title(of: pin))\(pin.arrival.map { ", \(Itinerary.Day.short($0))," } ?? "") isn't in this trip").note().lineLimit(3)
                Spacer(minLength: 8)
                Button(sized: "Add") { planner.join(pin) }
                    .controlSize(.small)
                    .help("Put this pin from your map in the trip")
                    .accessibilityLabel("Add \(planner.title(of: pin)) to this trip")
            }
            .padding(.vertical, 3)
        case .free(let nights, let next, let gap):
            TripLine { hole } content: {
                Text("\(Itinerary.Day.nights(nights)) free").note()
                addButton(between: gap, or: next == nil ? "Add a stop at the end" : "Add a stop at the start") { planner.place(before: next, between: gap) }
                    .help("Find somewhere to stay for these nights")
            }
        case .over(let nights, let stop):
            TripLine {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            } content: {
                Text(stop == nil ? "\(Itinerary.Day.nights(nights)) past your end date" : "\(Itinerary.Day.nights(nights)) too many before this booking")
                    .text(.note)
                    .lineLimit(nil)
            }
        case .drive(let from, let to, let offersStop): drive(from, to, offersStop: offersStop)
        }
    }

    private var hole: some View {
        Circle().stroke(Color.note, style: StrokeStyle(lineWidth: 1.2, dash: [2, 2.5])).frame(width: 12, height: 12)
    }

    /// The small button at the end of a line where a stop could go. VoiceOver says where that is.
    @ViewBuilder private func addButton(between gap: TripPlanner.Gap?, or label: String, action: @escaping () -> Void) -> some View {
        Spacer(minLength: 8)
        Button(sized: "Add a Stop", action: action)
            .controlSize(.small)
            .accessibilityLabel(gap.map { "Add a stop between \(planner.title(of: $0.from)) and \(planner.title(of: $0.to))" } ?? label)
    }

    /// The drive to a stop still ahead, if it's longer than they want to go in a day.
    private func longDrive(from: any Spot, to: Itinerary.Day) -> Drive? {
        planner.drives.drive(from: from, to: to.stop).flatMap { !to.stop.isMade && $0.hours > Double(longDrive) ? $0 : nil }
    }

    private func drive(_ from: any Spot, _ to: Itinerary.Day, offersStop: Bool) -> some View {
        let long = longDrive(from: from, to: to)
        return TripLine {
            Rectangle().fill(.tertiary).frame(width: 2, height: 24 * textSize.scale)
        } content: {
            if long != nil { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).padding(.trailing, 6).accessibilityLabel("Long drive") }
            Text(planner.drives.drive(from: from, to: to.stop)?.text ?? (planner.drives.isImpossible(from: from, to: to.stop) ? "No road between these"
                : planner.drives.isOffline ? "Drive time needs internet" : "Finding the drive…"))
                .note()
            if offersStop, let halfway = long?.halfway {
                let gap = TripPlanner.Gap(from: from, to: to.stop, halfway: halfway)
                addButton(between: gap, or: "") { planner.place(before: to.id, between: gap) }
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
            .modifier(StopLine(stop: stop, label: "\(planner.title(of: stop)), maybe") {} options: {
                Button("Add to Trip", systemImage: "plus") { planner.fitIn(stop) }
                Button("Remove", systemImage: "trash", role: .destructive) { planner.remove(stop) }
            })
            .padding(.vertical, 4)
            .id("\(stop.id)")
        }
    }
}

/// A stop in the list, with − and + for its nights while it's picked.
private struct StopRow: View {
    let day: Itinerary.Day

    @Environment(TravelStore.self) private var store
    @Environment(TripPlanner.self) private var planner

    var body: some View {
        let stop = day.stop, isTonight = day.isTonight(planner.today), isPicked = planner.isPicked(stop)
        TripLine {
            StopBadge(stop: stop, type: stop.typeID.flatMap(store.data.type), size: 28)
        } content: {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(planner.title(of: stop)).text(isTonight ? .heading : .body).lineLimit(2)
                    if stop.isMade, !isTonight { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.note) }
                }
                HStack(spacing: 5) {
                    // The days come first. “Booked” shrinks to its lock when there isn't room for both.
                    Text(day.text).layoutPriority(1)
                    if stop.booked != nil, !stop.isMade {
                        ViewThatFits(in: .horizontal) {
                            Label("Booked", systemImage: "lock.fill").labelStyle(CloseLabel()).fixedSize()
                            Image(systemName: "lock.fill").imageScale(.small)
                        }
                    }
                }
                .note()
                .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .modifier(StopLine(stop: stop, label: [planner.title(of: stop), day.text, isTonight ? "tonight" : stop.isMade ? "visited" : stop.booked != nil ? "booked" : "planned"].joined(separator: ", ")) {
            if isPicked, planner.canChangeNights(of: day) {
                NightsStepper(nights: stop.nights, name: planner.title(of: stop)) { planner.setNights($0, of: stop.id) }
            } else if isTonight {
                Text("Tonight").text(.note).fontWeight(.semibold)
                    .fixedSize()
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Color.accentColor.opacity(0.2), in: .capsule)
            }
        } options: {
            if !stop.isMade {
                Button("Move Up", systemImage: "arrow.up") { planner.move(stop.id, by: -1) }.disabled(!planner.canMove(stop.id, by: -1))
                Button("Move Down", systemImage: "arrow.down") { planner.move(stop.id, by: 1) }.disabled(!planner.canMove(stop.id, by: 1))
                Divider()
            }
            if planner.trip?.anchors.contains(where: { $0.id == stop.id }) ?? false {
                Button("Add a Stop After This", systemImage: "plus") { planner.place(after: stop.id) }
            }
            if !stop.isMade {
                Button("Move to Maybe", systemImage: "star") { if let trip = planner.trip { planner.setAside(stop, in: trip.id) } }
            }
            Button("Remove from Trip", systemImage: "trash", role: .destructive) { planner.remove(stop) }
        })
        .padding(.vertical, 5)
    }
}

/// Lets a stop's line be picked with a click, and shows its menu and, while it can be moved, a handle. A button would stop it from being dragged.
private struct StopLine<Extra: View, Options: View>: ViewModifier {
    let stop: Stop
    let label: String
    /// What goes between the words and the menu.
    @ViewBuilder let extra: Extra
    @ViewBuilder let options: Options

    @Environment(TripPlanner.self) private var planner

    func body(content: Content) -> some View {
        let isPicked = planner.isPicked(stop), isAhead = planner.trip?.stops.contains { $0.id == stop.id && !$0.isMade } ?? false
        HStack(spacing: 6) {
            content
                .contentShape(.rect)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
                .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction { planner.select(isPicked ? nil : stop.id) }
                .accessibilityActions { options }
            extra
            Menu { options } label: {
                Image(systemName: "ellipsis").foregroundStyle(Color.note).frame(width: 22, height: 24).contentShape(.rect)
            }
            // As on the visit types: the borderless style draws this icon too dark to see on a dark sidebar.
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .frame(width: 22, height: 24)
            .help("Move, change or remove this stop")
            .accessibilityLabel("Options for \(planner.title(of: stop))")
            if isAhead, !isPicked {
                Image(systemName: "line.3.horizontal").imageScale(.small).foregroundStyle(Color.note)
                    .help("Drag to change the order")
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 6)
        .background(isPicked ? Color.accentColor.opacity(0.18) : .clear, in: .rect(cornerRadius: 8))
        .contentShape(.rect)
        .onTapGesture { planner.select(isPicked ? nil : stop.id) }
        .contextMenu { options }
        .padding(.horizontal, -6)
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
