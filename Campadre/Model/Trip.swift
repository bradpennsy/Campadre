import Foundation

/// Somewhere to stay on a trip.
struct Stop: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var stateCode: String
    var name: String
    var latitude: Double
    var longitude: Double
    /// What to do there, once that's decided.
    var typeID: UUID?
    /// None for somewhere to see without staying over.
    var nights = 1
    /// The day it is booked from. Changes to the rest of the trip never move it.
    var booked: CalendarDay?
    /// The earliest it can be, set when a stop before it was skipped after its nights had passed.
    var notBefore: CalendarDay?
    var confirmation = ""
    var checkIn = ""
    var notes = ""
    /// The pin it became on arriving. From then on its name, spot, dates and visit type are the pin's.
    var placeID: UUID?

    var isMade: Bool { placeID != nil }
}

extension Stop {
    /// A stop already made, from its pin.
    init(_ place: Place) {
        self.init(stateCode: place.stateCode, name: place.name, latitude: place.latitude, longitude: place.longitude, typeID: place.typeID, placeID: place.id)
        follow(place)
    }

    fileprivate mutating func follow(_ place: Place) {
        (stateCode, name, latitude, longitude, typeID, notes) = (place.stateCode, place.name, place.latitude, place.longitude, place.typeID, place.notes)
        // With no leaving day on the pin, the stop's own nights stand.
        if let arrival = place.arrival, let departure = place.departure { nights = max(0, arrival.days(until: departure)) }
    }
}

/// Stops in the order they come, those already made first.
struct Trip: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var start: CalendarDay
    /// Roughly when it should be over.
    var end: CalendarDay?
    /// Where it sets out from. Nil for home, wherever that is set to.
    var origin: Origin?
    var stops: [Stop] = []
    /// Places to fit in somewhere, or that were skipped.
    var maybe: [Stop] = []

    var madeCount: Int { stops.prefix(while: \.isMade).count }

    /// Where one made on this day goes among those already made: after any from the same day.
    fileprivate func spot(for day: CalendarDay, among made: ArraySlice<Itinerary.Day>) -> Int { made.firstIndex { $0.arrival > day } ?? made.count }

    /// The stops that one still ahead can come right after: the last one made and all those ahead.
    var anchors: [Stop] { Array(stops.dropFirst(max(0, madeCount - 1))) }

    /// The stop that something new right after this one would push back, or nil at the end. Nothing goes in among those already made.
    func stop(after other: UUID?) -> Stop? {
        let spot = max(madeCount, stops.firstIndex { $0.id == other }.map { $0 + 1 } ?? 0)
        return spot < stops.count ? stops[spot] : nil
    }
}

/// A trip worked out day by day. Only bookings and stops already made have dates of their own; the rest follow from the order and the nights.
struct Itinerary: Equatable {
    struct Day: Identifiable, Equatable {
        /// With its pin's name, spot and visit type, if it has been made.
        let stop: Stop
        let arrival: CalendarDay
        let departure: CalendarDay
        /// Nights before it with nowhere to stay that can still be filled.
        let free: Int
        /// Nights before it with nowhere to stay that have passed.
        let missed: Int
        /// How many nights the stops before it run past its booking.
        let over: Int

        var id: UUID { stop.id }

        func isTonight(_ today: CalendarDay) -> Bool { stop.isMade && arrival <= today && today < departure }
    }

    let days: [Day]
    /// Nights left after the last stop, or nil when the trip has no end date.
    let freeAtEnd: Int?
    /// How many nights the stops run past the end date.
    let overAtEnd: Int
    /// Nights with nowhere to stay since the last stop was over, up to the end date. None when the trip has no end date.
    let missedAtEnd: Int

    /// All the nights that can still be filled, or nil when the trip has no end date.
    var free: Int? { freeAtEnd.map { $0 + days.map(\.free).reduce(0, +) } }

    init(_ trip: Trip, places: [Place], today: CalendarDay = .today) {
        let pins = Dictionary(places.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        /// The day the stops so far are over.
        var next = trip.start
        days = trip.stops.map { stop in
            var stop = stop
            let arrival: CalendarDay
            if let pin = stop.placeID.flatMap({ pins[$0] }) {
                stop.follow(pin)
                arrival = pin.arrival ?? next
            } else {
                arrival = stop.booked ?? max(next, stop.notBefore ?? next)
            }
            let gap = next.days(until: arrival)
            let free = stop.isMade ? 0 : max(0, max(next, today).days(until: arrival))
            let day = Day(stop: stop, arrival: arrival, departure: arrival.adding(stop.nights), free: free,
                          missed: max(0, gap - free), over: stop.isMade ? 0 : max(0, -gap))
            next = day.departure
            return day
        }
        freeAtEnd = trip.end.map { max(0, max(next, today).days(until: $0)) }
        overAtEnd = trip.end.map { max(0, $0.days(until: next)) } ?? 0
        missedAtEnd = trip.end.map { max(0, next.days(until: min(today, $0))) } ?? 0
    }

    /// The stops ahead whose day has come, to ask one by one whether they made it.
    func due(_ today: CalendarDay = .today) -> [Day] { days.filter { !$0.stop.isMade && $0.arrival <= today } }
}

// MARK: - Changing trips

extension TravelData {
    func trip(_ id: UUID?) -> Trip? { trips.first { $0.id == id } }

    func itinerary(for trip: Trip, today: CalendarDay = .today) -> Itinerary { Itinerary(trip, places: places, today: today) }

    /// Everywhere a trip goes, in order, with where it sets out from.
    func route(of trip: Trip) -> [any Spot] { (startPoint(of: trip).map { [$0] } ?? []) + itinerary(for: trip).days.map(\.stop) }

    var routes: [[any Spot]] { trips.map(route) }

    /// The trip to show when none was chosen: the one under way, else the next one, else the last.
    func currentTrip(_ today: CalendarDay = .today) -> Trip? {
        let byStart = trips.sorted { $0.start < $1.start }
        return byStart.last { $0.start <= today && today <= lastDay(of: $0) } ?? byStart.first { $0.start > today } ?? byStart.last
    }

    func lastDay(of trip: Trip) -> CalendarDay {
        max(trip.end ?? trip.start, itinerary(for: trip).days.last?.departure ?? trip.start)
    }

    mutating func change(_ trip: UUID, _ edit: (inout Trip) -> Void) {
        guard let i = trips.firstIndex(where: { $0.id == trip }) else { return }
        edit(&trips[i])
    }

    /// Changes a stop, whether it's in the trip or under Maybe.
    mutating func changeStop(_ stop: UUID, in trip: UUID, _ edit: (inout Stop) -> Void) {
        change(trip) { trip in
            if let i = trip.stops.firstIndex(where: { $0.id == stop }) { edit(&trip.stops[i]) }
            if let i = trip.maybe.firstIndex(where: { $0.id == stop }) { edit(&trip.maybe[i]) }
        }
    }

    /// Adds a stop before another one, or at the end. It never goes before one already made.
    mutating func add(_ stop: Stop, to trip: UUID, before other: UUID? = nil) {
        change(trip) { trip in
            let spot = trip.stops.firstIndex { $0.id == other } ?? trip.stops.count
            trip.stops.insert(stop, at: max(spot, trip.madeCount))
        }
    }

    /// Reorders the stops ahead. Those already made stay where they are.
    mutating func moveStops(in trip: UUID, from rows: IndexSet, to offset: Int) {
        change(trip) { trip in
            let made = trip.madeCount
            guard rows.allSatisfy({ $0 >= made && $0 < trip.stops.count }), offset <= trip.stops.count else { return }
            let moving = rows.map { trip.stops[$0] }
            let spot = max(offset, made) - rows.count { $0 < max(offset, made) }
            trip.stops.removeAll { stop in moving.contains { $0.id == stop.id } }
            trip.stops.insert(contentsOf: moving, at: spot)
        }
    }

    /// Moves a stop ahead to right after another one, or to the front when none is given.
    mutating func moveStop(_ stop: UUID, after other: UUID?, in trip: UUID) {
        guard stop != other, let stops = self.trip(trip)?.stops, let from = stops.firstIndex(where: { $0.id == stop }) else { return }
        moveStops(in: trip, from: [from], to: stops.firstIndex { $0.id == other }.map { $0 + 1 } ?? 0)
    }

    /// Makes a stay longer or shorter. For one already made, its pin's dates change too.
    mutating func setNights(_ nights: Int, of stop: UUID, in trip: UUID) {
        let nights = max(0, nights)
        changeStop(stop, in: trip) { $0.nights = nights }
        if let made = self.trip(trip)?.stops.first(where: { $0.id == stop })?.placeID, let i = places.firstIndex(where: { $0.id == made }), let arrival = places[i].arrival {
            places[i].departure = nights == 0 ? nil : arrival.adding(nights)
        }
    }

    /// Turns a stop into a pin, in among those already made by its day: the one planned unless another is given. The stay before it ends that day if it would overlap, and its own ends by the day of the next one made.
    mutating func arrive(at stop: UUID, in trip: UUID, as type: UUID, on day: CalendarDay? = nil) {
        guard let now = self.trip(trip), let planned = itinerary(for: now).days.first(where: { $0.id == stop }), !planned.stop.isMade else { return }
        let arrival = day ?? planned.arrival, made = itinerary(for: now).days.prefix(now.madeCount), spot = now.spot(for: arrival, among: made)
        if spot > 0, made[spot - 1].departure > arrival, let i = places.firstIndex(where: { $0.id == made[spot - 1].stop.placeID }), let came = places[i].arrival {
            setNights(came.days(until: arrival), of: made[spot - 1].id, in: trip)
        }
        var arrived = planned.stop
        if spot < made.count { arrived.nights = min(arrived.nights, arrival.days(until: made[spot].arrival)) }
        let pin = Place(stateCode: arrived.stateCode, typeID: type, name: arrived.name, latitude: arrived.latitude, longitude: arrived.longitude,
                        arrival: arrival, departure: arrived.nights == 0 ? nil : arrival.adding(arrived.nights), notes: arrived.notes)
        places.append(pin)
        (arrived.typeID, arrived.placeID) = (type, pin.id)
        change(trip) { trip in
            trip.stops.removeAll { $0.id == stop }
            trip.stops.insert(arrived, at: spot)
        }
    }

    /// Takes a stop out of the trip but keeps it under Maybe, without its booked day.
    mutating func setAside(_ stop: UUID, in trip: UUID, today: CalendarDay = .today) {
        holdStop(after: stop, in: trip, today: today)
        change(trip) { trip in
            guard let i = trip.stops.firstIndex(where: { $0.id == stop && !$0.isMade }) else { return }
            var idea = trip.stops.remove(at: i)
            (idea.booked, idea.notBefore) = (nil, nil)
            trip.maybe.append(idea)
        }
    }

    /// Moves a stop from Maybe to the end of the trip.
    mutating func fitIn(_ stop: UUID, in trip: UUID) {
        change(trip) { trip in
            guard let i = trip.maybe.firstIndex(where: { $0.id == stop }) else { return }
            trip.stops.append(trip.maybe.remove(at: i))
        }
    }

    /// Takes a stop off the trip. A pin it became stays on the map.
    mutating func removeStop(_ stop: UUID, from trip: UUID, today: CalendarDay = .today) {
        holdStop(after: stop, in: trip, today: today)
        change(trip) { trip in
            trip.stops.removeAll { $0.id == stop }
            trip.maybe.removeAll { $0.id == stop }
        }
    }

    /// Keeps the stop after one being taken out from sliding back into nights that have passed.
    private mutating func holdStop(after stop: UUID, in trip: UUID, today: CalendarDay) {
        guard let now = self.trip(trip), let i = now.stops.firstIndex(where: { $0.id == stop }), i + 1 < now.stops.count else { return }
        let day = itinerary(for: now, today: today).days[i]
        let earliest = min(day.departure, max(day.arrival, today))
        guard earliest > day.arrival else { return }
        change(trip) { $0.stops[i + 1].notBefore = max(earliest, $0.stops[i + 1].notBefore ?? earliest) }
    }

    /// Deletes a pin, along with the trip stop it came from.
    mutating func removePlace(_ id: UUID, today: CalendarDay = .today) {
        for trip in trips {
            for stop in trip.stops where stop.placeID == id { removeStop(stop.id, from: trip.id, today: today) }
        }
        places.removeAll { $0.id == id }
    }

    /// Stops already made have nothing to show without their pins.
    mutating func dropLostStops() {
        let pins = Set(places.map(\.id))
        for i in trips.indices { trips[i].stops.removeAll { $0.placeID.map { !pins.contains($0) } ?? false } }
    }

    /// Adds a pin or replaces it. When its dates change, so do its nights and its place in the trip it belongs to.
    mutating func save(_ pin: Place) {
        guard let i = places.firstIndex(where: { $0.id == pin.id }) else { return places.append(pin) }
        let old = places[i]
        places[i] = pin
        for trip in trips {
            guard let stop = trip.stops.first(where: { $0.placeID == pin.id }) else { continue }
            if old.departure != nil, pin.departure == nil { changeStop(stop.id, in: trip.id) { $0.nights = 0 } }
            if old.arrival != pin.arrival, let came = pin.arrival { putInOrder(stop.id, came, in: trip.id) }
        }
    }

    /// Moves a stop already made to where its day belongs among the others, if it's out of order.
    private mutating func putInOrder(_ stop: UUID, _ came: CalendarDay, in trip: UUID) {
        guard var now = self.trip(trip), let from = now.stops.firstIndex(where: { $0.id == stop }) else { return }
        let moving = now.stops.remove(at: from)
        let made = itinerary(for: now).days.prefix(now.madeCount)
        if made.prefix(from).allSatisfy({ $0.arrival <= came }), made.dropFirst(from).allSatisfy({ came <= $0.arrival }) { return }
        now.stops.insert(moving, at: now.spot(for: came, among: made))
        change(trip) { $0 = now }
    }

    // MARK: Trips from pins

    /// Dated pins from this trip's days that it doesn't have yet, each with the stop it would come before. Stays the plan already covers don't count.
    func looseStays(for trip: Trip, today: CalendarDay = .today) -> [(pin: Place, next: UUID?)] {
        let used = Set(trips.flatMap(\.stops).compactMap(\.placeID)), days = itinerary(for: trip, today: today).days
        return places.filter { !used.contains($0.id) }.compactMap { pin in pin.arrival.map { (pin, $0) } }.sorted { $0.1 < $1.1 }.compactMap { pin, came in
            let spot = days.firstIndex { !$0.stop.isMade || $0.arrival > came } ?? days.count
            let left = spot == 0 ? trip.start : days[spot - 1].departure
            // The end date is only a rough one, so a few days past it still count.
            guard left <= came, came <= today, came <= max(left, trip.end ?? left).adding(3) else { return nil }
            return (pin, spot < days.count ? days[spot].id : nil)
        }
    }

    /// Puts a pin already on the map into a trip, in among the stops made by its day.
    mutating func join(_ place: UUID, to trip: UUID) {
        guard let pin = places.first(where: { $0.id == place }), let now = self.trip(trip), !now.stops.contains(where: { $0.placeID == place }) else { return }
        let spot = pin.arrival.map { now.spot(for: $0, among: itinerary(for: now).days.prefix(now.madeCount)) } ?? now.madeCount
        change(trip) { $0.stops.insert(Stop(pin), at: spot) }
    }

    /// The latest run of dated pins that aren't in a trip yet, in order. Up to three nights in a row can be missing. Empty when there aren't at least two.
    var looseRun: [Place] {
        let used = Set(trips.flatMap(\.stops).compactMap(\.placeID))
        let dated = places.filter { $0.arrival != nil && !used.contains($0.id) }.sorted { ($0.arrival!, $0.departure ?? $0.arrival!) < ($1.arrival!, $1.departure ?? $1.arrival!) }
        var run: [Place] = []
        for pin in dated.reversed() {
            if let next = run.first?.arrival, (pin.departure ?? pin.arrival!).days(until: next) > 3 { break }
            run.insert(pin, at: 0)
        }
        return run.count < 2 ? [] : run
    }

    /// A trip made of pins already on the map.
    static func trip(from pins: [Place]) -> Trip? {
        guard let start = pins.first?.arrival else { return nil }
        return Trip(name: "\(start.date.formatted(.dateTime.month(.wide))) trip", start: start, stops: pins.map { Stop($0) })
    }
}
