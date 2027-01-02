import Foundation
import Testing

private func day(_ month: Int, _ day: Int, _ year: Int = 2027) -> CalendarDay { CalendarDay(year: year, month: month, day: day) }

private func stop(_ name: String, _ nights: Int, booked: CalendarDay? = nil) -> Stop {
    Stop(stateCode: "NM", name: name, latitude: 35, longitude: -106, nights: nights, booked: booked)
}

/// The trip in the plan: April 3 to about April 20, with Caprock Canyons booked for the 9th.
struct TripTests {
    let before = day(3, 1)
    var data = TravelData.starter
    let id: UUID

    init() {
        let trip = Trip(name: "Spring", start: day(4, 3), end: day(4, 20),
                        stops: [stop("Hot Springs", 4), stop("Oklahoma City", 1), stop("Caprock Canyons", 3, booked: day(4, 9)), stop("Santa Fe", 5)])
        id = trip.id
        data.trips = [trip]
    }

    var trip: Trip { data.trips[0] }
    func plan(_ today: CalendarDay? = nil) -> Itinerary { data.itinerary(for: data.trips[0], today: today ?? before) }
    func named(_ name: String) -> UUID { (trip.stops + trip.maybe).first { $0.name == name }!.id }
    func arrivals(_ today: CalendarDay? = nil) -> [CalendarDay] { plan(today).days.map(\.arrival) }

    // MARK: Dates

    @Test func countsDays() {
        #expect(day(12, 30, 2026).adding(3) == day(1, 2))
        #expect(day(3, 13).adding(1) == day(3, 14) && day(3, 14).days(until: day(3, 15)) == 1)
        #expect(day(2, 27, 2028).days(until: day(3, 1, 2028)) == 3 && day(3, 1, 2028).days(until: day(2, 27, 2028)) == -3)
        #expect(day(4, 3).adding(0) == day(4, 3) && day(4, 3).adding(-3) == day(3, 31))
    }

    @Test func datesFollowFromTheOrderAndTheNights() {
        #expect(arrivals() == [day(4, 3), day(4, 7), day(4, 9), day(4, 12)])
        #expect(plan().days.map(\.free) == [0, 0, 1, 0])
        #expect(plan().freeAtEnd == 3 && plan().free == 4 && plan().overAtEnd == 0)
    }

    @Test mutating func aLongerStayUsesFreeNightsAndLeavesTheBooking() {
        data.setNights(5, of: named("Hot Springs"), in: id)
        #expect(arrivals() == [day(4, 3), day(4, 8), day(4, 9), day(4, 12)])
        #expect(plan().days[2].free == 0 && plan().days[2].over == 0 && plan().free == 3)
    }

    @Test mutating func saysHowManyNightsDontFitBeforeABooking() {
        data.setNights(6, of: named("Hot Springs"), in: id)
        #expect(plan().days[2].over == 1 && plan().days[2].arrival == day(4, 9))
        #expect(plan().days[3].arrival == day(4, 12))
    }

    @Test mutating func staysAfterTheBookingSlide() {
        data.setNights(9, of: named("Santa Fe"), in: id)
        #expect(plan().overAtEnd == 1 && plan().freeAtEnd == 0)
        data.setNights(4, of: named("Caprock Canyons"), in: id)
        #expect(plan().days[3].arrival == day(4, 13) && plan().overAtEnd == 2)
    }

    @Test mutating func aTripCanGoWithoutAnEnd() {
        data.trips[0].end = nil
        #expect(plan().free == nil && plan().freeAtEnd == nil && plan().overAtEnd == 0)
        data.trips[0].stops = []
        #expect(plan().days.isEmpty)
        data.trips[0].end = day(4, 5)
        #expect(plan().free == 2)
    }

    @Test mutating func aStopToSeeTakesNoNights() {
        data.add(stop("Cadillac Ranch", 0), to: id, before: named("Caprock Canyons"))
        #expect(arrivals() == [day(4, 3), day(4, 7), day(4, 8), day(4, 9), day(4, 12)])
        data.setNights(-2, of: named("Cadillac Ranch"), in: id)
        #expect(trip.stops[2].nights == 0)
    }

    // MARK: Changing the order

    @Test mutating func addsStopsInBetween() {
        data.add(stop("Amarillo", 1), to: id, before: named("Caprock Canyons"))
        #expect(trip.stops.map(\.name) == ["Hot Springs", "Oklahoma City", "Amarillo", "Caprock Canyons", "Santa Fe"])
        #expect(plan().days[3].free == 0)
        data.add(stop("Zion", 2), to: id)
        #expect(trip.stops.last?.name == "Zion")
        data.add(stop("Dallas", 1), to: id, before: named("Hot Springs"))
        #expect(trip.stops.first?.name == "Dallas" && arrivals()[1] == day(4, 4))
        data.arrive(at: named("Dallas"), in: id, as: data.types[1].id)
        data.add(stop("Too late", 1), to: id, before: named("Dallas"))
        #expect(trip.stops.prefix(2).map(\.name) == ["Dallas", "Too late"])
    }

    @Test mutating func reordersOnlyStopsAhead() {
        data.arrive(at: named("Hot Springs"), in: id, as: data.types[1].id)
        data.moveStops(in: id, from: [3], to: 0)
        #expect(trip.stops.map(\.name) == ["Hot Springs", "Santa Fe", "Oklahoma City", "Caprock Canyons"])
        data.moveStops(in: id, from: [0], to: 3)
        #expect(trip.stops.map(\.name) == ["Hot Springs", "Santa Fe", "Oklahoma City", "Caprock Canyons"])
        data.moveStops(in: id, from: [1], to: 4)
        #expect(trip.stops.map(\.name) == ["Hot Springs", "Oklahoma City", "Caprock Canyons", "Santa Fe"])
        data.moveStops(in: id, from: [2], to: 3)
        #expect(trip.stops.map(\.name) == ["Hot Springs", "Oklahoma City", "Caprock Canyons", "Santa Fe"])
    }

    @Test mutating func movesAStopToRightAfterAnother() {
        data.moveStop(named("Santa Fe"), after: named("Hot Springs"), in: id)
        #expect(trip.stops.map(\.name) == ["Hot Springs", "Santa Fe", "Oklahoma City", "Caprock Canyons"])
        data.moveStop(named("Hot Springs"), after: named("Oklahoma City"), in: id)
        #expect(trip.stops.map(\.name) == ["Santa Fe", "Oklahoma City", "Hot Springs", "Caprock Canyons"])
        data.moveStop(named("Caprock Canyons"), after: nil, in: id)
        #expect(trip.stops.map(\.name) == ["Caprock Canyons", "Santa Fe", "Oklahoma City", "Hot Springs"])
        data.arrive(at: named("Caprock Canyons"), in: id, as: data.types[1].id)
        data.moveStop(named("Hot Springs"), after: nil, in: id)
        #expect(trip.stops.map(\.name) == ["Caprock Canyons", "Hot Springs", "Santa Fe", "Oklahoma City"])
        data.moveStop(named("Caprock Canyons"), after: named("Oklahoma City"), in: id)
        #expect(trip.stops.first?.name == "Caprock Canyons")
    }

    @Test mutating func knowsWhichStopsAnotherCanComeAfter() {
        #expect(trip.stop(after: named("Oklahoma City"))?.name == "Caprock Canyons" && trip.stop(after: named("Santa Fe")) == nil)
        #expect(trip.stop(after: nil)?.name == "Hot Springs" && trip.anchors.count == 4)
        data.arrive(at: named("Hot Springs"), in: id, as: data.types[1].id)
        data.arrive(at: named("Oklahoma City"), in: id, as: data.types[1].id)
        #expect(trip.anchors.map(\.name) == ["Oklahoma City", "Caprock Canyons", "Santa Fe"])
        // Nothing new can come between two already made, so it goes right after the last of them.
        #expect(trip.stop(after: named("Hot Springs"))?.name == "Caprock Canyons")
    }

    // MARK: Stays the plan didn't have

    private mutating func addPin(_ name: String, _ from: CalendarDay, _ to: CalendarDay?) {
        data.places.append(Place(stateCode: "NM", typeID: data.types[0].id, name: name, latitude: 35, longitude: -106, arrival: from, departure: to))
    }

    private func loose(_ today: CalendarDay) -> [String] {
        data.looseStays(for: trip, today: today).map { stay in "\(stay.pin.name) > \(trip.stops.first { $0.id == stay.next }?.name ?? "end")" }
    }

    @Test mutating func findsPinsFromTheTripsDaysThatItDoesNotHave() {
        data.arrive(at: named("Hot Springs"), in: id, as: data.types[1].id)
        data.arrive(at: named("Caprock Canyons"), in: id, as: data.types[1].id)
        addPin("Little Rock", day(4, 7), day(4, 9))
        addPin("Long ago", day(3, 20), day(3, 22))
        addPin("During Hot Springs", day(4, 4), day(4, 5))
        addPin("Amarillo", day(4, 12), nil)
        addPin("Not there yet", day(4, 15), day(4, 16))
        #expect(loose(day(4, 13)) == ["Little Rock > Caprock Canyons", "Amarillo > Oklahoma City"])
    }

    @Test mutating func findsPinsAfterTheLastStopUntilTheTripIsOver() {
        data.trips[0].stops = []
        addPin("First", day(4, 3), day(4, 5))
        addPin("Week after", day(4, 27), day(4, 28))
        #expect(loose(day(4, 30)) == ["First > end"])
        data.trips[0].end = nil
        addPin("Soon after", day(4, 6), day(4, 8))
        addPin("Next", day(4, 10), day(4, 12))
        #expect(loose(day(4, 30)) == ["First > end", "Soon after > end"])
        data.join(data.places[0].id, to: id)
        data.join(data.places[2].id, to: id)
        #expect(loose(day(4, 30)) == ["Next > end"])
    }

    @Test mutating func aPinJoinsTheTripOnItsOwnDays() {
        data.arrive(at: named("Hot Springs"), in: id, as: data.types[1].id)
        data.arrive(at: named("Caprock Canyons"), in: id, as: data.types[1].id)
        addPin("Little Rock", day(4, 7), day(4, 9))
        let pin = data.places.last!.id, pins = data.places.count
        #expect(plan(day(4, 11)).days[1].missed == 2)
        data.join(pin, to: id)
        #expect(trip.stops.map(\.name) == ["Hot Springs", "Little Rock", "Caprock Canyons", "Oklahoma City", "Santa Fe"])
        #expect(plan(day(4, 11)).days.map(\.missed) == [0, 0, 0, 0, 0] && data.places.count == pins && trip.madeCount == 3)
        data.join(pin, to: id)
        #expect(trip.stops.count == 5)
        addPin("Lubbock", day(4, 12), day(4, 14))
        data.join(data.places.last!.id, to: id)
        #expect(trip.stops[3].name == "Lubbock" && plan(day(4, 13)).days[4].arrival == day(4, 14))
    }

    @Test mutating func countsNightsMissedSinceTheLastStop() {
        #expect(plan(day(4, 17)).missedAtEnd == 0)
        #expect(plan(day(4, 19)).missedAtEnd == 2 && plan(day(4, 19)).freeAtEnd == 1)
        #expect(plan(day(6, 1)).missedAtEnd == 3)
        data.trips[0].end = nil
        #expect(plan(day(6, 1)).missedAtEnd == 0)
    }

    // MARK: On the road

    @Test mutating func aPlannedStopIsNotVisitedUntilTheyArrive() throws {
        #expect(data.markedStates.isEmpty && data.topType(in: "NM") == nil)
        data.changeStop(named("Hot Springs"), in: id) { $0.notes = "Site 12" }
        data.arrive(at: named("Hot Springs"), in: id, as: data.types[1].id)
        let pin = try #require(data.places.first)
        #expect(pin.name == "Hot Springs" && pin.arrival == day(4, 3) && pin.departure == day(4, 7) && pin.notes == "Site 12")
        #expect(data.topType(in: "NM")?.id == data.types[1].id && trip.stops[0].placeID == pin.id)
        #expect(arrivals() == [day(4, 3), day(4, 7), day(4, 9), day(4, 12)])
        data.arrive(at: named("Hot Springs"), in: id, as: data.types[1].id)
        #expect(data.places.count == 1)
    }

    @Test mutating func asksAboutTheNextStopOnItsDay() {
        #expect(plan(day(4, 2)).due(day(4, 2)).isEmpty)
        #expect(plan(day(4, 3)).due(day(4, 3)).map(\.stop.name) == ["Hot Springs"])
        data.arrive(at: named("Hot Springs"), in: id, as: data.types[1].id)
        #expect(plan(day(4, 6)).due(day(4, 6)).isEmpty)
        #expect(plan(day(4, 12)).due(day(4, 12)).map(\.stop.name) == ["Oklahoma City", "Caprock Canyons", "Santa Fe"])
        #expect(plan().days[0].isTonight(day(4, 6)) && !plan().days[0].isTonight(day(4, 7)) && !plan().days[1].isTonight(day(4, 7)))
    }

    @Test mutating func skippingAStopWhoseNightsHavePassedKeepsTheOthersWhereTheyWere() throws {
        let today = day(4, 13)
        #expect(plan(today).due(today).count == 4)
        data.setAside(named("Hot Springs"), in: id, today: today)
        #expect(arrivals(today) == [day(4, 7), day(4, 9), day(4, 12)])
        #expect(plan(today).days[0].missed == 4 && plan(today).days[0].free == 0)
        data.arrive(at: named("Oklahoma City"), in: id, as: data.types[1].id)
        #expect(data.places.last?.arrival == day(4, 7) && data.places.last?.departure == day(4, 8))
        data.setAside(named("Caprock Canyons"), in: id, today: today)
        #expect(arrivals(today) == [day(4, 7), day(4, 12)])
        data.arrive(at: named("Santa Fe"), in: id, as: data.types[1].id)
        #expect(data.places.last?.arrival == day(4, 12) && plan(today).due(today).isEmpty)
        #expect(trip.maybe.allSatisfy { $0.notBefore == nil && $0.booked == nil })
        // Deleting a pin leaves its nights empty too.
        data.trips[0].stops.append(stop("Taos", 2))
        data.removePlace(data.places.last!.id, today: today)
        #expect(arrivals(today) == [day(4, 7), day(4, 13)])
    }

    @Test mutating func skippingTodaysStopMovesTheNextOneToToday() {
        data.setAside(named("Hot Springs"), in: id, today: day(4, 4))
        #expect(arrivals(day(4, 4)) == [day(4, 4), day(4, 9), day(4, 12)])
        data.setAside(named("Caprock Canyons"), in: id, today: day(4, 4))
        #expect(arrivals(day(4, 4)) == [day(4, 4), day(4, 5)])
    }

    @Test mutating func arrivingEarlyEndsTheStayBefore() {
        data.arrive(at: named("Hot Springs"), in: id, as: data.types[1].id)
        data.arrive(at: named("Santa Fe"), in: id, as: data.types[0].id, on: day(4, 5))
        #expect(data.places[0].departure == day(4, 5) && data.places[1].arrival == day(4, 5) && data.places[1].departure == day(4, 10))
        #expect(trip.stops.map(\.name) == ["Hot Springs", "Santa Fe", "Oklahoma City", "Caprock Canyons"])
        #expect(plan(day(4, 5)).days[3].over == 2)
    }

    @Test mutating func aStopConfirmedLateGoesWhereItsDayIs() {
        data.arrive(at: named("Hot Springs"), in: id, as: data.types[1].id)
        // They told the app about Santa Fe first, and only then that they had made it to Caprock Canyons on the way.
        data.arrive(at: named("Santa Fe"), in: id, as: data.types[1].id, on: day(4, 11))
        data.arrive(at: named("Caprock Canyons"), in: id, as: data.types[1].id)
        #expect(trip.stops.map(\.name) == ["Hot Springs", "Caprock Canyons", "Santa Fe", "Oklahoma City"])
        #expect(arrivals(day(4, 11)) == [day(4, 3), day(4, 9), day(4, 11), day(4, 16)])
        // It was planned to last a night longer than there was before Santa Fe.
        #expect(data.places.first { $0.name == "Caprock Canyons" }?.departure == day(4, 11))
        #expect(plan(day(4, 11)).days.map(\.missed) == [0, 2, 0, 0])
    }

    @Test mutating func movingOnTheSameDayLeavesNoNightBehind() {
        data.arrive(at: named("Hot Springs"), in: id, as: data.types[1].id)
        data.arrive(at: named("Oklahoma City"), in: id, as: data.types[1].id, on: day(4, 3))
        #expect(data.places[0].departure == nil && plan().days[0].stop.nights == 0 && plan().days[0].departure == day(4, 3))
        #expect(plan(day(4, 3)).days.filter { $0.isTonight(day(4, 3)) }.map(\.stop.name) == ["Oklahoma City"])
    }

    @Test mutating func aPinsNewDatesChangeItsTrip() {
        for name in ["Hot Springs", "Oklahoma City", "Caprock Canyons"] { data.arrive(at: named(name), in: id, as: data.types[1].id) }
        var pin = data.places[2]
        (pin.arrival, pin.departure) = (day(4, 1), day(4, 2))
        data.save(pin)
        #expect(trip.stops.map(\.name) == ["Caprock Canyons", "Hot Springs", "Oklahoma City", "Santa Fe"])
        #expect(arrivals() == [day(4, 1), day(4, 3), day(4, 7), day(4, 8)])
        // Without a day of its own, it stays after the stop it's behind.
        pin = data.places[0]
        (pin.arrival, pin.departure) = (nil, nil)
        data.save(pin)
        #expect(trip.stops.map(\.name) == ["Caprock Canyons", "Hot Springs", "Oklahoma City", "Santa Fe"])
    }

    @Test mutating func takingOutALeavingDayTakesOutItsNights() {
        data.arrive(at: named("Hot Springs"), in: id, as: data.types[1].id)
        var pin = data.places[0]
        pin.departure = nil
        data.save(pin)
        #expect(plan().days[0].stop.nights == 0 && arrivals()[1] == day(4, 3))
        // One that never had a leaving day counts as a night, since they may well still be there.
        addPin("Amarillo", day(4, 4), nil)
        data.join(data.places[1].id, to: id)
        data.places[1].notes = "Windy"
        data.save(data.places[1])
        #expect(plan().days[1].stop.nights == 1 && plan().days[1].stop.notes == "Windy")
    }

    @Test mutating func savingANewPinAddsIt() {
        data.save(Place(stateCode: "NM", typeID: data.types[0].id, name: "Taos", latitude: 36.4, longitude: -105.6))
        #expect(data.places.map(\.name) == ["Taos"] && trip.stops.count == 4)
    }

    @Test mutating func stayingLongerMovesWhatIsAheadAndThePin() {
        data.arrive(at: named("Hot Springs"), in: id, as: data.types[1].id)
        data.setNights(5, of: named("Hot Springs"), in: id)
        #expect(data.places[0].departure == day(4, 8) && arrivals()[1] == day(4, 8))
    }

    @Test mutating func followsChangesToThePin() {
        data.arrive(at: named("Hot Springs"), in: id, as: data.types[1].id)
        data.places[0].name = "Lake Catherine"
        data.places[0].departure = day(4, 6)
        #expect(plan().days[0].stop.name == "Lake Catherine" && plan().days[0].stop.nights == 3 && arrivals()[1] == day(4, 6))
        data.places[0].arrival = nil
        data.places[0].departure = nil
        #expect(arrivals()[0] == day(4, 3))
        data.removePlace(data.places[0].id)
        #expect(trip.stops.map(\.name) == ["Oklahoma City", "Caprock Canyons", "Santa Fe"])
    }

    @Test func nightsThatHavePassedAreNotFree() {
        #expect(plan(day(4, 18)).freeAtEnd == 2)
        #expect(plan(day(4, 25)).free == 0)
    }

    @Test mutating func skippedStopsGoToMaybeAndBack() {
        data.setAside(named("Caprock Canyons"), in: id)
        #expect(trip.maybe.map(\.name) == ["Caprock Canyons"] && trip.maybe[0].booked == nil && trip.stops.count == 3)
        #expect(plan().days[2].arrival == day(4, 8))
        data.fitIn(named("Caprock Canyons"), in: id)
        #expect(trip.maybe.isEmpty && trip.stops.last?.name == "Caprock Canyons")
        data.arrive(at: named("Hot Springs"), in: id, as: data.types[1].id)
        data.setAside(named("Hot Springs"), in: id)
        #expect(trip.maybe.isEmpty)
        data.removeStop(named("Santa Fe"), from: id)
        #expect(trip.stops.count == 3)
    }

    // MARK: From pins

    @Test func findsTheLatestRunOfDatedPins() {
        var d = TravelData.starter
        func pin(_ name: String, _ from: CalendarDay?, _ to: CalendarDay?) { d.places.append(Place(stateCode: "NM", typeID: d.types[0].id, name: name, latitude: 35, longitude: -106, arrival: from, departure: to)) }
        pin("Lived", nil, nil)
        pin("C", day(12, 28), day(12, 31))
        pin("Old", day(11, 1), day(11, 5))
        pin("A", day(12, 18), day(12, 19))
        pin("B", day(12, 20), day(12, 27))
        #expect(d.looseRun.map(\.name) == ["A", "B", "C"])
        let trip = TravelData.trip(from: d.looseRun)!
        d.trips = [trip]
        #expect(trip.name == "December trip" && trip.start == day(12, 18) && d.trips[0].madeCount == 3)
        let plan = d.itinerary(for: trip, today: day(12, 28))
        #expect(plan.days.map(\.missed) == [0, 1, 1] && plan.days.map(\.free) == [0, 0, 0] && plan.days[2].isTonight(day(12, 28)))
        #expect(d.looseRun.isEmpty)
    }

    @Test mutating func picksTheTripUnderWay() {
        data.trips.append(Trip(name: "Later", start: day(9, 1), end: day(9, 9)))
        #expect(data.currentTrip(day(4, 10))?.name == "Spring" && data.currentTrip(day(6, 1))?.name == "Later")
        #expect(data.currentTrip(day(12, 1))?.name == "Later" && data.currentTrip(day(1, 1))?.name == "Spring")
        #expect(TravelData.starter.currentTrip() == nil)
    }

    // MARK: With the rest of the map

    @Test mutating func survivesSavingAndOldMapsHaveNone() throws {
        data.arrive(at: named("Hot Springs"), in: id, as: data.types[1].id)
        data.setAside(named("Santa Fe"), in: id)
        let saved = try JSONEncoder().encode(data)
        #expect(try TravelStore.read(saved) == data)
        var old = try #require(JSONSerialization.jsonObject(with: saved) as? [String: Any])
        old["trips"] = nil
        #expect(try TravelStore.read(JSONSerialization.data(withJSONObject: old)).trips.isEmpty)
        old = try #require(JSONSerialization.jsonObject(with: saved) as? [String: Any])
        old["places"] = []
        #expect(try TravelStore.read(JSONSerialization.data(withJSONObject: old)).trips[0].stops.map(\.name) == ["Oklahoma City", "Caprock Canyons"])
    }

    @Test mutating func deletedTypesLetGoOfStopsAhead() {
        let camped = data.types[1].id, hotel = data.types[2].id
        data.changeStop(named("Santa Fe"), in: id) { $0.typeID = camped }
        #expect(!data.isInUse(camped))
        #expect(data.deleteType(camped, movingTo: nil) && trip.stops[3].typeID == nil)
        data.changeStop(named("Santa Fe"), in: id) { $0.typeID = hotel }
        #expect(data.deleteType(hotel, movingTo: data.types[0].id) && trip.stops[3].typeID == data.types[0].id)
    }

    @Test mutating func clearingTheMapClearsTrips() {
        #expect(data.travelSummary == "0 states, 0 places and 1 trip")
        data.clearTravels()
        #expect(data.trips.isEmpty)
    }
}
