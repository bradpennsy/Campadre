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
        get { store.data.trip(draftTrip) == nil ? nil : unsaved }
        set { unsaved = newValue }
    }
    private var unsaved: Stop?
    private var draftTrip: UUID?
    /// The stop whose details are showing.
    var selection: UUID?
    /// Set while the next stop should go in the middle of a drive.
    private(set) var between: Gap?
    /// Whether the map is waiting for a spot to add.
    private(set) var isPlacing = false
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
    private(set) var today = CalendarDay.today

    let store: TravelStore
    let drives: DriveTimes
    @ObservationIgnored private let settings: UserDefaults
    private var chosen: UUID? { didSet { settings.set(chosen?.uuidString, forKey: "openTrip") } }
    /// The stop they said "Not Yet" to, and when. It is asked about again the next day.
    private var notYet: String? { didSet { settings.set(notYet, forKey: "notYet") } }
    /// The draft as it started out, to tell whether losing it would matter.
    @ObservationIgnored private var blank: Stop?

    struct Gap: Equatable {
        let from: any Spot
        let to: Stop
        let halfway: CLLocationCoordinate2D

        static func == (a: Gap, b: Gap) -> Bool { a.to.id == b.to.id && a.halfway.latitude == b.halfway.latitude && a.halfway.longitude == b.halfway.longitude }
    }

    struct Arrival {
        let stop: Stop
        let trip: UUID
        let day: CalendarDay?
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
        notYet = settings.string(forKey: "notYet")
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.today = .today }
        }
    }

    var trip: Trip? { store.data.trip(chosen) ?? store.data.currentTrip(today) }
    var plan: Itinerary? { trip.map { store.data.itinerary(for: $0, today: today) } }

    /// Where the trip's first drive begins, if that isn't at its first stop.
    var start: StartPoint? { trip.flatMap(store.data.startPoint) }

    /// Everywhere the trip goes, in order, start included.
    var route: [any Spot] { (start.map { [$0] } ?? []) + (plan?.days.map(\.stop) ?? []) }

    /// The stop whose details are showing, wherever in the trip it is.
    var selected: Stop? {
        plan?.days.first { $0.id == selection }?.stop ?? trip?.maybe.first { $0.id == selection }
    }

    // MARK: Trips

    func show(_ trip: UUID) {
        leaveDraft { [self] in
            chosen = trip
            (selection, notice) = (nil, nil)
            overviews += 1
        }
    }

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

    /// Waits for a click on the map or a search. With a drive given, the stop goes between its ends.
    func place(between gap: Gap? = nil) {
        leaveDraft { [self] in
            (selection, notice, between, isPlacing) = (nil, nil, gap, true)
        }
    }

    func stopPlacing() { (between, isPlacing) = (nil, false) }

    /// Starts a new stop at a spot, or moves the one being added there.
    func put(at spot: CLLocationCoordinate2D, in state: USState, name: String? = nil) {
        guard let trip else { return }
        notice = nil
        if var moved = draft {
            (moved.latitude, moved.longitude, moved.stateCode) = (spot.latitude, spot.longitude, state.code)
            // A name that came with the last spot goes with it. One that was typed stays.
            if moved.name == blank?.name {
                moved.name = name ?? ""
                blank?.name = moved.name
            }
            draft = moved
        } else {
            let stop = Stop(stateCode: state.code, name: name ?? "", latitude: spot.latitude, longitude: spot.longitude)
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

    func saveDraft(asMaybe: Bool = false) {
        guard var stop = draft, let trip else { return }
        let next = between?.to.id
        if asMaybe {
            stop.booked = nil
            store.update("Add to Maybe") { $0.change(trip.id) { $0.maybe.append(stop) } }
        } else {
            store.update("Add Stop") { $0.add(stop, to: trip.id, before: next) }
        }
        dropDraft()
        selection = nil
        overviews += 1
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

    func select(_ stop: UUID?) {
        leaveDraft { [self] in
            notice = nil
            selection = stop
        }
    }

    /// The day the new stop would fall on.
    var draftArrival: CalendarDay? {
        guard var draft, let trip else { return nil }
        draft.booked = nil
        var data = store.data
        data.add(draft, to: trip.id, before: between?.to.id)
        return data.trip(trip.id).flatMap { data.itinerary(for: $0, today: today).days.first { $0.id == draft.id }?.arrival }
    }

    // MARK: On the road

    /// The stop to ask about: the first one whose day has come, with how many more there are.
    var due: (day: Itinerary.Day, trip: Trip, more: Int)? {
        for trip in store.data.trips.sorted(by: { $0.start > $1.start }) {
            let due = store.data.itinerary(for: trip, today: today).due(today)
            if let day = due.first, notYet != snooze(day.id) { return (day, trip, due.count - 1) }
        }
        return nil
    }

    private func snooze(_ stop: UUID) -> String { "\(stop) \(today.text)" }

    func askTomorrow(about stop: UUID) { notYet = snooze(stop) }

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

    func fitIn(_ stop: Stop) {
        guard let trip else { return }
        store.update("Add to Trip") { $0.fitIn(stop.id, in: trip.id) }
    }

    func remove(_ stop: Stop) {
        guard let trip else { return }
        store.update("Remove Stop") { $0.removeStop(stop.id, from: trip.id, today: today) }
        if selection == stop.id { selection = nil }
        say("Removed \(title(of: stop)).")
    }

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

    func canMove(_ stop: UUID, by step: Int) -> Bool {
        guard let trip, let i = trip.stops.firstIndex(where: { $0.id == stop }), !trip.stops[i].isMade else { return false }
        return (trip.madeCount ..< trip.stops.count).contains(i + step)
    }

    func title(of stop: Stop) -> String {
        stop.name.isEmpty ? StateAtlas.shared[stop.stateCode].map { "Stop in \($0.name)" } ?? "Stop" : stop.name
    }

    func title(of spot: any Spot) -> String {
        switch spot {
        case let stop as Stop: title(of: stop)
        case let start as StartPoint: start == store.data.home ? "Home" : start.name
        default: ""
        }
    }

    private func say(_ text: String) { notice = Notice(text: text, undoes: store.history.undos.last?.id) }
}

extension Itinerary.Day {
    /// "Apr 12 – 15, 3 nights"
    var text: String {
        stop.nights == 0 ? "\(Self.short(arrival)), no overnight" : "\(span), \(Self.nights(stop.nights))"
    }

    /// "Apr 12 – 15" or "Dec 31 – Jan 1"
    private var span: String {
        "\(Self.short(arrival)) – \(arrival.month == departure.month ? "\(departure.day)" : Self.short(departure))"
    }

    static func short(_ day: CalendarDay) -> String { day.date.formatted(.dateTime.month(.abbreviated).day()) }

    static func nights(_ count: Int) -> String { "\(count) night\(count == 1 ? "" : "s")" }
}
