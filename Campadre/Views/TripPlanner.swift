import Foundation
import MapKit
import Observation

/// Which side of the app is showing.
enum AppMode: String {
    case visited, trips
}

/// What's open on the Trips side, and the steps that take more than one click.
@MainActor @Observable
final class TripPlanner {
    /// A stop being added. It isn't part of the trip until it is saved, and is gone if the trip is.
    var draft: Stop? {
        get {
            guard var stop = unsaved, store.data.trip(draftTrip) != nil else { return nil }
            // Its visit type may have been deleted since it was chosen.
            if let type = stop.typeID, store.data.type(type) == nil { stop.typeID = nil }
            return stop
        }
        set { unsaved = newValue }
    }
    private var unsaved: Stop?
    private var draftTrip: UUID?
    /// The stop whose details are showing.
    var selection: UUID? { didSet { if selection != oldValue { isMoving = false } } }
    /// The stop the new one goes before, or nil for the end of the trip.
    private(set) var next: UUID? {
        get { followers.first { id in trip?.stops.contains { $0.id == id && (past != nil || !$0.isMade) } == true } }
        set { followers = trip.flatMap { trip in trip.stops.firstIndex { $0.id == newValue }.map { trip.stops[$0...].map(\.id) } } ?? [] }
    }
    /// That stop and all those behind it, so the new one keeps its place if the first of them leaves the trip.
    private var followers: [UUID] = []
    /// Set while the next stop should go between two others.
    private(set) var between: Gap?
    /// Set while the next stop is for nights already over, so it goes straight onto the map as visited.
    var past: Past?
    /// Whether the map is waiting for a spot to add.
    private(set) var isPlacing = false
    /// Whether the next click on the map moves the stop that's open.
    var isMoving = false
    /// A stop they have reached but not said what they're doing at. Undo may have taken it away since.
    var arriving: Arrival? {
        reached.flatMap { arrival in
            store.data.trip(arrival.trip)?.stops.contains { $0.id == arrival.stop.id && !$0.isMade } == true ? arrival : nil
        }
    }
    private var reached: Arrival?
    var notice: Notice?
    /// The new trip or changed trip details being filled in.
    var form: TripForm?
    var deleting: Trip?
    var isSettingHome = false
    /// What to do once an unfinished new stop is out of the way.
    var afterDraft: (() -> Void)?
    /// Somewhere for the map to show, picked from search.
    var look: MKCoordinateRegion?
    /// Goes up when the map should show the whole trip again.
    private(set) var overviews = 0
    /// The part of the map in view, for searching there first.
    @ObservationIgnored var visible: MKCoordinateRegion?
    private(set) var today = CalendarDay.today

    let store: TravelStore
    let drives: DriveTimes
    @ObservationIgnored private let settings: UserDefaults
    private var chosen: UUID? { didSet { settings.set(chosen?.uuidString, forKey: "openTrip") } }
    /// The stops they said "Not Yet" to, and the day they last did. Each is asked about again the next day.
    private var notYet: [String: String] { didSet { settings.set(notYet, forKey: "notYet") } }
    /// The draft as it started out, to tell whether losing it would matter.
    @ObservationIgnored private var blank: Stop?

    struct Gap {
        let from: any Spot
        let to: Stop
        /// The middle of the drive, when it's long enough to want a stop there.
        var halfway: CLLocationCoordinate2D?

        /// Around the middle of a long drive, or else both ends.
        var area: MKCoordinateRegion {
            halfway.map { MKCoordinateRegion(center: $0, latitudinalMeters: 160_000, longitudinalMeters: 160_000) } ?? MKCoordinateRegion(around: [from.coordinate, to.coordinate])
        }
    }

    /// Nights that went by without a stop.
    struct Past {
        var arrival: CalendarDay
        let nights: Int
    }

    struct Arrival: Identifiable {
        let stop: Stop
        let trip: UUID
        /// The day they got there. Nil for the one planned.
        var day: CalendarDay?
        /// The days it may have been, latest first, when that has to be asked.
        var days: [CalendarDay] = []
        var id: UUID { stop.id }
    }

    struct Notice {
        let text: String
        /// The change it can undo. It goes away once that is no longer the latest one.
        var undoes: UndoHistory.Step.ID?
    }

    struct TripForm: Identifiable {
        let id = UUID()
        /// Nil for a new trip.
        var trip: UUID?
        var name = ""
        var start: CalendarDay? = .today
        var end: CalendarDay?
        /// Where it sets out from, or nil for home.
        var origin: Trip.Origin?
        /// Pins to begin a new trip with.
        var pins: [Place] = []
    }

    init(store: TravelStore, drives: DriveTimes, settings: UserDefaults = .standard) {
        (self.store, self.drives, self.settings) = (store, drives, settings)
        chosen = settings.string(forKey: "openTrip").flatMap(UUID.init)
        notYet = settings.dictionary(forKey: "notYet") as? [String: String] ?? [:]
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.today = .today }
        }
    }

    /// The trip that's open. While a stop is being added that's its trip, even once another would be the current one.
    var trip: Trip? { (draft == nil ? nil : store.data.trip(draftTrip)) ?? store.data.trip(chosen) ?? store.data.currentTrip(today) }
    var plan: Itinerary? { trip.map { store.data.itinerary(for: $0, today: today) } }

    /// Where the trip's first drive begins, if that isn't at its first stop.
    var start: StartPoint? { trip.flatMap(store.data.startPoint) }

    /// Everywhere the trip goes, in order, start included.
    var route: [any Spot] { trip.map(store.data.route) ?? [] }

    /// The stop whose details are showing, wherever in the trip it is.
    var selected: Stop? {
        plan?.days.first { $0.id == selection }?.stop ?? trip?.maybe.first { $0.id == selection }
    }

    /// Whether this is the stop to mark as open. Not while a new one's panel is showing instead.
    func isPicked(_ stop: Stop) -> Bool { selection == stop.id && draft == nil }

    // MARK: Trips

    func show(_ trip: UUID) {
        leaveDraft { [self] in
            chosen = trip
            (selection, notice) = (nil, nil)
            overviews += 1
        }
    }

    func showWholeTrip() { overviews += 1 }

    func newTrip(from pins: [Place] = []) {
        let trip = TravelData.trip(from: pins)
        form = TripForm(name: trip?.name ?? "", start: trip?.start ?? today, pins: pins)
    }

    func editTrip() {
        guard let trip else { return }
        form = TripForm(trip: trip.id, name: trip.name, start: trip.start, end: trip.end, origin: trip.origin)
    }

    func save(_ form: TripForm) {
        guard let start = form.start else { return }
        let typed = form.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = typed.isEmpty ? "\(start.date.formatted(.dateTime.month(.wide))) trip" : typed
        if let id = form.trip {
            store.update("Edit Trip") { $0.change(id) { ($0.name, $0.start, $0.end, $0.origin) = (name, start, form.end, form.origin) } }
        } else {
            let trip = Trip(name: name, start: start, end: form.end, origin: form.origin, stops: form.pins.map { Stop($0) })
            store.update("New Trip") { $0.trips.append(trip) }
            show(trip.id)
        }
    }

    func delete(_ trip: Trip) {
        store.update("Delete Trip") { $0.trips.removeAll { $0.id == trip.id } }
        (selection, draft, chosen) = (nil, nil, nil)
        stopPlacing()
        overviews += 1
        say("Deleted “\(trip.name)”.")
    }

    // MARK: Adding stops

    /// Waits for a click on the map or a search. The stop goes after the one that's open, or at the end.
    func place() { place(after: selection) }

    /// The same, for right after a stop.
    func place(after stop: UUID?) {
        let next = follower(of: stop)
        leaveDraft { [self] in
            (selection, notice, self.next, isPlacing) = (nil, nil, next, true)
        }
    }

    /// The same, for a certain stretch of the trip, which the map then shows.
    func place(before next: UUID?, between gap: Gap?, past: Past? = nil) {
        leaveDraft { [self] in
            (selection, notice, self.next, between, self.past, isPlacing) = (nil, nil, next, gap, past, true)
            look = gap?.area
        }
    }

    func stopPlacing() { (next, between, past, isPlacing) = (nil, nil, nil, false) }

    /// What a new stop right after this one would go before. Nil, for the end, when there is no such stop or nothing can go there.
    private func follower(of stop: UUID?) -> UUID? {
        guard let stop, let trip, trip.anchors.contains(where: { $0.id == stop }) else { return nil }
        return trip.stop(after: stop)?.id
    }

    /// The stop the new one comes after, or nil at the front of the trip.
    var draftAnchor: UUID? {
        get {
            guard let trip else { return nil }
            return trip.stops[..<(trip.stops.firstIndex { $0.id == next } ?? trip.stops.count)].last?.id
        }
        set { next = trip?.stop(after: newValue)?.id }
    }

    /// Starts a new stop at a spot, or moves the one being added or moved there.
    func put(at spot: CLLocationCoordinate2D, in state: USState, name: String? = nil) {
        guard let trip else { return }
        notice = nil
        if isMoving, let stop = selected {
            isMoving = false
            store.update("Move Stop") { $0.changeStop(stop.id, in: trip.id) { ($0.latitude, $0.longitude, $0.stateCode) = (spot.latitude, spot.longitude, state.code) } }
            return
        }
        if var moved = draft {
            (moved.latitude, moved.longitude, moved.stateCode) = (spot.latitude, spot.longitude, state.code)
            // A name that came with the last spot goes with it. One that was typed stays.
            if moved.name == blank?.name {
                moved.name = name ?? ""
                blank?.name = moved.name
            }
            draft = moved
        } else {
            if !isPlacing { next = follower(of: selection) }
            let stop = Stop(stateCode: state.code, name: name ?? "", latitude: spot.latitude, longitude: spot.longitude, nights: past?.nights ?? 1)
            (draftTrip, draft, blank, selection) = (trip.id, stop, stop, nil)
        }
        if name == nil { nameSpot() }
    }

    /// Suggests a name for a clicked spot from the nearest town.
    private func nameSpot() {
        guard let draft, draft.name.isEmpty else { return }
        Task {
            let found = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: draft.latitude, longitude: draft.longitude)).first
            guard let town = found?.locality ?? found?.subAdministrativeArea, self.draft?.id == draft.id, self.draft?.name == "",
                  self.draft?.latitude == draft.latitude, self.draft?.longitude == draft.longitude else { return }
            self.draft?.name = "Near \(town)"
            blank?.name = "Near \(town)"
        }
    }

    /// Whether losing the new stop would lose something typed or chosen. Where it sits doesn't count: one click puts it back.
    var draftHasChanges: Bool {
        guard let draft, var blank else { return false }
        (blank.latitude, blank.longitude, blank.stateCode) = (draft.latitude, draft.longitude, draft.stateCode)
        return draft != blank
    }

    /// Somewhere already stayed needs a visit type before it can go on the map.
    var canSaveDraft: Bool { past == nil || draft?.typeID != nil }

    var unsavedDetail: String { canSaveDraft ? "If you don't add it, what you entered will be lost." : "To add it, first choose what you did there." }

    func saveDraft(asMaybe: Bool = false) {
        guard canSaveDraft, var stop = draft, let trip else { return }
        var pinID: UUID?
        if let past, let type = stop.typeID {
            let pin = Place(stateCode: stop.stateCode, typeID: type, name: stop.name, latitude: stop.latitude, longitude: stop.longitude, arrival: past.arrival,
                            departure: stop.nights == 0 ? nil : past.arrival.adding(stop.nights), notes: stop.notes)
            pinID = pin.id
            store.update("Add Stop") {
                $0.places.append(pin)
                $0.join(pin.id, to: trip.id)
            }
        } else if asMaybe {
            stop.booked = nil
            store.update("Add to Maybe") { $0.change(trip.id) { $0.maybe.append(stop) } }
        } else {
            store.update("Add Stop") { [next] in $0.add(stop, to: trip.id, before: next) }
        }
        dropDraft()
        selection = nil
        overviews += 1
        if asMaybe {
            say("Added \(title(of: stop)) to Maybe.")
            revealed = stop.id
        } else {
            sayAdded(self.trip?.stops.first { $0.id == stop.id || pinID != nil && $0.placeID == pinID }?.id)
        }
    }

    func dropDraft() {
        (draft, blank) = (nil, nil)
        stopPlacing()
    }

    /// Goes on once there is no unfinished new stop, asking first if it would lose anything.
    func leaveDraft(_ next: @escaping () -> Void) {
        if draftHasChanges {
            afterDraft = next
        } else {
            dropDraft()
            next()
        }
    }

    /// A stop for the list to scroll to.
    var revealed: UUID?

    func select(_ stop: UUID?) {
        leaveDraft { [self] in
            notice = nil
            selection = stop
        }
    }

    /// The days the new stop would get.
    var draftDay: Itinerary.Day? {
        guard let draft, let trip else { return nil }
        if let past { return Itinerary.Day(stop: draft, arrival: past.arrival, departure: past.arrival.adding(draft.nights), free: 0, missed: 0, over: 0) }
        var data = store.data
        data.add(draft, to: trip.id, before: next)
        return data.trip(trip.id).flatMap { data.itinerary(for: $0, today: today).days.first { $0.id == draft.id } }
    }

    // MARK: Moving through the list

    /// Where the trip has got to: tonight's stop, else the next one, else the last.
    var current: UUID? {
        guard let days = plan?.days else { return nil }
        return (days.first { $0.isTonight(today) } ?? days.first { !$0.stop.isMade } ?? days.last)?.id
    }

    /// Opens the stop above or below the one that's open.
    func step(_ step: Int) {
        guard let trip, let from = selection ?? current else { return }
        let stops = (trip.stops + trip.maybe).map(\.id)
        guard let i = stops.firstIndex(of: from) else { return }
        // The first press only shows where the keys start from.
        select(stops[selection == nil ? i : min(max(i + step, 0), stops.count - 1)])
    }

    // MARK: On the road

    /// The stop to ask about: the first one whose day has come, with how many more there are.
    var due: (day: Itinerary.Day, trip: Trip, more: Int)? {
        for trip in store.data.trips.sorted(by: { $0.start > $1.start }) {
            let due = store.data.itinerary(for: trip, today: today).due(today)
            if let day = due.first, saidNotYet(to: day.stop) != today { return (day, trip, due.count - 1) }
        }
        return nil
    }

    private func saidNotYet(to stop: Stop) -> CalendarDay? { notYet[stop.id.uuidString].flatMap(CalendarDay.init) }

    func askTomorrow(about stop: Stop) {
        let ahead = Set(store.data.trips.flatMap(\.stops).filter { !$0.isMade }.map(\.id.uuidString))
        notYet = notYet.filter { ahead.contains($0.key) }.merging([stop.id.uuidString: today.text]) { $1 }
        notice = Notice(text: "Campadre will ask about \(title(of: stop)) again tomorrow.")
    }

    /// Puts a stop whose day has come on the map. If they weren't there yet when last asked, it can have been any day since.
    func confirm(_ day: Itinerary.Day, in trip: UUID) {
        if let asked = saidNotYet(to: day.stop), day.arrival <= asked, asked < today {
            reached = Arrival(stop: day.stop, trip: trip, days: (0...asked.days(until: today)).map { today.adding(-$0) })
        } else {
            arrive(at: day.stop, in: trip)
        }
    }

    /// Puts a stop on the map as visited, first asking what they're doing there if that was never chosen.
    func arrive(at stop: Stop, in trip: UUID, on day: CalendarDay? = nil) {
        if let type = stop.typeID {
            finishArriving(Arrival(stop: stop, trip: trip, day: day), as: type)
        } else {
            reached = Arrival(stop: stop, trip: trip, day: day)
        }
    }

    func finishArriving(_ arrival: Arrival, as type: UUID) {
        reached = nil
        store.update("Arrive") { $0.arrive(at: arrival.stop.id, in: arrival.trip, as: type, on: arrival.day) }
        say("\(title(of: arrival.stop)) is on your map now.")
    }

    func cancelArriving() { reached = nil }

    func setAside(_ stop: Stop, in trip: UUID) {
        store.update("Move to Maybe") { $0.setAside(stop.id, in: trip, today: today) }
        if selection == stop.id { selection = nil }
        say("Moved \(title(of: stop)) to Maybe.")
    }

    /// Puts a stop from Maybe at the end of the trip and leaves it open, so it can be put somewhere else.
    func fitIn(_ stop: Stop) {
        guard let trip else { return }
        leaveDraft { [self] in
            store.update("Add to Trip") { $0.fitIn(stop.id, in: trip.id) }
            selection = stop.id
            sayAdded(stop.id)
        }
    }

    /// Dated pins from the trip's days that it doesn't have, each with the stop it would come before.
    var looseStays: [(pin: Place, next: UUID?)] { trip.map { store.data.looseStays(for: $0, today: today) } ?? [] }

    /// Puts a pin already on the map into the trip.
    func join(_ pin: Place) {
        guard let trip else { return }
        leaveDraft { [self] in
            store.update("Add to Trip") { $0.join(pin.id, to: trip.id) }
            selection = nil
            sayAdded(self.trip?.stops.first { $0.placeID == pin.id }?.id)
        }
    }

    private func sayAdded(_ stop: UUID?) {
        guard let day = plan?.days.first(where: { $0.id == stop }) else { return }
        say("Added \(title(of: day.stop)), \(day.span).")
        revealed = day.id
    }

    func remove(_ stop: Stop) {
        guard let trip else { return }
        store.update("Remove Stop") { $0.removeStop(stop.id, from: trip.id, today: today) }
        if selection == stop.id { selection = nil }
        say(stop.isMade ? "Removed \(title(of: stop)) from this trip. It's still on your map." : "Removed \(title(of: stop)).")
    }

    /// Takes out whichever stop is open.
    func removeSelected() { if draft == nil, let selected { remove(selected) } }

    func setNights(_ nights: Int, of stop: UUID) {
        guard let trip else { return }
        store.update("Change Nights", merging: "nights \(stop)") { $0.setNights(nights, of: stop, in: trip.id) }
    }

    /// Whether a stay can still be made longer or shorter: anything ahead, and where they are now.
    func canChangeNights(of day: Itinerary.Day) -> Bool { !day.stop.isMade || (day.arrival <= today && today <= day.departure) }

    func move(_ stop: UUID, by step: Int) {
        guard let trip, let i = trip.stops.firstIndex(where: { $0.id == stop }) else { return }
        store.update("Change Order") { $0.moveStops(in: trip.id, from: [i], to: step < 0 ? i - 1 : i + 2) }
    }

    func move(_ stop: UUID, after other: UUID?) {
        guard let trip else { return }
        store.update("Change Order") { $0.moveStop(stop, after: other, in: trip.id) }
        revealed = stop
    }

    func canMove(_ stop: UUID, by step: Int) -> Bool {
        guard let trip, let i = trip.stops.firstIndex(where: { $0.id == stop }), !trip.stops[i].isMade else { return false }
        return (trip.madeCount ..< trip.stops.count).contains(i + step)
    }

    func title(of stop: Stop) -> String {
        stop.name.isEmpty ? StateAtlas.shared[stop.stateCode].map { "Stop in \($0.name)" } ?? "Stop" : stop.name
    }

    func title(of pin: Place) -> String { pin.name.isEmpty ? store.data.type(pin.typeID)?.name ?? "Place" : pin.name }

    func title(of spot: any Spot) -> String {
        switch spot {
        case let stop as Stop: title(of: stop)
        case let start as StartPoint: start == store.data.home ? "Home" : start.name
        default: ""
        }
    }

    /// What to tell them now, unless the change it would undo is no longer the latest.
    var currentNotice: Notice? { notice.flatMap { $0.undoes == nil || $0.undoes == store.history.undos.last?.id ? $0 : nil } }

    private func say(_ text: String) { notice = Notice(text: text, undoes: store.history.undos.last?.id) }
}

extension Itinerary.Day {
    /// "Apr 12 – 15, 3 nights"
    var text: String {
        stop.nights == 0 ? "\(span), no overnight" : "\(span), \(Self.nights(stop.nights))"
    }

    /// "Apr 12 – 15", "Dec 31 – Jan 1", or only "Apr 12" without a night there
    var span: String {
        arrival == departure ? Self.short(arrival) : "\(Self.short(arrival)) – \(arrival.month == departure.month ? "\(departure.day)" : Self.short(departure))"
    }

    static func short(_ day: CalendarDay) -> String { day.date.formatted(.dateTime.month(.abbreviated).day()) }

    /// "Dec 23, 2026"
    static func full(_ day: CalendarDay) -> String { day.date.formatted(date: .abbreviated, time: .omitted) }

    static func nights(_ count: Int) -> String { "\(count) night\(count == 1 ? "" : "s")" }
}
