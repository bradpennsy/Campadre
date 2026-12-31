import Foundation

/// A day on the calendar, such as July 4, 2026. Unlike a `Date`, it stays the same day when the Mac's time zone changes.
struct CalendarDay: Hashable, Comparable, Sendable {
    var year: Int
    var month: Int
    var day: Int

    init(year: Int, month: Int, day: Int) {
        (self.year, self.month, self.day) = (year, month, day)
    }

    /// The day it is at a moment, in a time zone.
    init(_ moment: Date, in zone: TimeZone = .current) {
        let parts = Self.calendar(zone).dateComponents([.year, .month, .day], from: moment)
        self.init(year: parts.year ?? 0, month: parts.month ?? 0, day: parts.day ?? 0)
    }

    static var today: CalendarDay { CalendarDay(.now) }

    /// Noon that day here, for date pickers and for showing. Noon, because clock changes can skip midnight.
    var date: Date {
        Self.calendar(.current).date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .now
    }

    func adding(_ days: Int) -> CalendarDay {
        // Counted in UTC, where every day has 24 hours.
        CalendarDay(noon.addingTimeInterval(Double(days) * 86_400), in: .gmt)
    }

    /// Negative when the other day is earlier.
    func days(until other: CalendarDay) -> Int { Int((other.noon.timeIntervalSince(noon) / 86_400).rounded()) }

    private var noon: Date { Self.calendar(.gmt).date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast }

    /// 2026-07-04
    var text: String { String(format: "%04d-%02d-%02d", year, month, day) }

    /// Reads 2026-07-04. Nil for anything else.
    init?(_ text: String) {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1 ... 12).contains(parts[1]), (1 ... 31).contains(parts[2]) else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    static func < (a: CalendarDay, b: CalendarDay) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }

    private static func calendar(_ zone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }
}

extension CalendarDay: Codable {
    init(from decoder: Decoder) throws {
        let saved = try decoder.singleValueContainer()
        guard let text = try? saved.decode(String.self) else {
            self.init(savedMoment: try saved.decode(Date.self))
            return
        }
        guard let day = CalendarDay(text) else {
            throw DecodingError.dataCorruptedError(in: saved, debugDescription: "“\(text)” isn't a date.")
        }
        self = day
    }

    func encode(to encoder: Encoder) throws {
        var saved = encoder.singleValueContainer()
        try saved.encode(text)
    }

    /// Maps used to save a day as the moment it began, wherever the Mac was then.
    init(savedMoment moment: Date, in zone: TimeZone = .current) {
        let here = CalendarDay(moment, in: zone)
        let start = Self.calendar(zone).startOfDay(for: moment)
        let utc = TimeZone.gmt
        let clock = Self.calendar(utc).dateComponents([.hour, .minute, .second], from: moment)
        // Midnight anywhere from the East Coast to Hawaii is 4 to 10 in the morning of the same day in UTC.
        let wasMidnightInTheUS = (4 ... 10).contains(clock.hour ?? 0) && clock.minute == 0 && clock.second == 0
        self = moment != start && wasMidnightInTheUS ? CalendarDay(moment, in: utc) : here
    }
}
