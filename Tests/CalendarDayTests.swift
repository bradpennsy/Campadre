import Foundation
import Testing

struct CalendarDayTests {
    let july4 = CalendarDay(year: 2026, month: 7, day: 4)

    /// Midnight on a day in a time zone, which is how maps used to save it.
    func midnight(_ day: CalendarDay, _ zone: String) throws -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        return try #require(calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day)))
    }

    static let us = ["America/New_York", "America/Chicago", "America/Denver", "America/Phoenix", "America/Los_Angeles", "America/Anchorage", "Pacific/Honolulu"]

    /// Summer and winter, for every pairing of where a date was entered and where the map is opened.
    @Test(arguments: us, us) func oldDatesKeepTheirDayAnywhereInTheUS(entered: String, opened: String) throws {
        let zone = try #require(TimeZone(identifier: opened))
        for day in [july4, CalendarDay(year: 2026, month: 12, day: 31), CalendarDay(year: 2027, month: 1, day: 1)] {
            #expect(CalendarDay(savedMoment: try midnight(day, entered), in: zone) == day)
        }
    }

    @Test func oldDatesEnteredAbroadAreRightThere() throws {
        #expect(CalendarDay(savedMoment: try midnight(july4, "Europe/Paris"), in: try #require(TimeZone(identifier: "Europe/Paris"))) == july4)
    }

    @Test func isSavedAsPlainText() throws {
        let saved = try JSONEncoder().encode([july4])
        #expect(String(decoding: saved, as: UTF8.self) == #"["2026-07-04"]"#)
        #expect(try JSONDecoder().decode([CalendarDay].self, from: saved) == [july4])
    }

    @Test(arguments: [#"["yesterday"]"#, #"["2026-13-01"]"#, #"["2026-07"]"#, #"[""]"#])
    func nonsenseIsRefused(text: String) {
        #expect(throws: DecodingError.self) { try JSONDecoder().decode([CalendarDay].self, from: Data(text.utf8)) }
    }

    @Test func pickersGetTheSameDayBack() {
        for month in 1 ... 12 { for day in 1 ... 28 {
            let day = CalendarDay(year: 2026, month: month, day: day)
            #expect(CalendarDay(day.date) == day)
        } }
        #expect(july4 < CalendarDay(year: 2026, month: 7, day: 5))
        #expect(CalendarDay(year: 2025, month: 12, day: 31) < july4)
    }

    @Test func mapsWithOldDatesOpen() throws {
        let moment = try midnight(july4, "America/Chicago").timeIntervalSinceReferenceDate
        let old = """
        {"manualMarks":{},"places":[{"id":"33333333-3333-3333-3333-333333333333","stateCode":"OK","typeID":"22222222-2222-2222-2222-222222222222",
          "name":"Lake","latitude":34.5,"longitude":-97,"notes":"","arrival":\(moment)}],
         "types":[{"id":"22222222-2222-2222-2222-222222222222","name":"Camped","colorHex":"A67C4A"}]}
        """
        let data = try TravelStore.read(Data(old.utf8))
        #expect(data.places.first?.arrival == july4)
        #expect(data.places.first?.departure == nil)
        #expect(String(decoding: data.spreadsheet(), as: UTF8.self).contains("Lake,2026-07-04,,"))
    }
}
