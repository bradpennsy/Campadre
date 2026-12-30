import Foundation

/// Somewhere on the map that a drive can go from or to.
protocol Spot: Sendable {
    var latitude: Double { get }
    var longitude: Double { get }
}

extension Stop: Spot {}

/// Where a trip sets out from: home, or somewhere picked for one trip.
struct StartPoint: Codable, Hashable, Spot {
    var name: String
    var address: String
    var latitude: Double
    var longitude: Double

    /// The name too, unless the address already has it.
    var label: String { address.contains(name) ? address : "\(name), \(address)" }
}

extension Trip {
    /// Where a trip starts when that isn't home.
    enum Origin: Codable, Hashable, Sendable {
        case place(StartPoint)
        /// It just begins at its first stop.
        case firstStop
    }
}

extension TravelData {
    /// Where the drive to a trip's first stop begins, or nil when there isn't one to count.
    func startPoint(of trip: Trip) -> StartPoint? {
        let start: StartPoint?
        switch trip.origin {
        case nil: start = home
        case .place(let place): start = place
        case .firstStop: start = nil
        }
        // Within a couple of hundred meters they are already there.
        guard let start, let first = itinerary(for: trip).days.first?.stop,
              abs(first.latitude - start.latitude) < 0.002, abs(first.longitude - start.longitude) < 0.002 else { return start }
        return nil
    }

    /// Changes home. Trips that are over keep starting from the old one.
    mutating func setHome(_ new: StartPoint?, today: CalendarDay = .today) {
        if let old = home {
            for i in trips.indices where trips[i].origin == nil && lastDay(of: trips[i]) < today { trips[i].origin = .place(old) }
        }
        home = new
    }
}
