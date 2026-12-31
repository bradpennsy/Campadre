import CoreLocation
import MapKit
import Observation

/// The drive between two stops.
struct Drive: Codable, Equatable, Sendable {
    var seconds: Double
    var meters: Double
    /// Latitude and longitude of each bend in the road.
    var line: [[Double]]

    var coordinates: [CLLocationCoordinate2D] { line.map { CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) } }

    /// To the nearest half hour, which is as good as a guess about traffic gets.
    var hours: Double { (seconds / 1800).rounded() / 2 }

    /// "5½ hr drive", or "25 min drive" for short ones.
    var text: String {
        guard seconds >= 3420 else { return "\(max(5, Int((seconds / 300).rounded()) * 5)) min drive" }
        let whole = Int(hours)
        return "\(whole)\(hours > Double(whole) ? "½" : "") hr drive"
    }

    /// Roughly where the drive is half done.
    var halfway: CLLocationCoordinate2D? {
        let points = coordinates.map(MKMapPoint.init)
        let steps = zip(points, points.dropFirst()).map { $0.distance(to: $1) }
        var left = steps.reduce(0, +) / 2
        for (i, step) in steps.enumerated() {
            if left <= step {
                let part = step == 0 ? 0 : left / step
                return MKMapPoint(x: points[i].x + (points[i + 1].x - points[i].x) * part, y: points[i].y + (points[i + 1].y - points[i].y) * part).coordinate
            }
            left -= step
        }
        return points.first?.coordinate
    }
}

/// Drive times from Apple Maps. Each is kept on disk, so a trip still shows them without a signal.
@MainActor @Observable
final class DriveTimes {
    typealias Finder = @Sendable (_ from: CLLocationCoordinate2D, _ to: CLLocationCoordinate2D) async throws -> Drive

    private var known: [String: Drive]
    /// Drives Apple Maps has no road for, such as to Hawaii.
    private var impossible: Set<String> = []
    /// Whether the last try failed, most likely for lack of a signal.
    private(set) var isOffline = false

    @ObservationIgnored private let file: URL
    @ObservationIgnored private let find: Finder

    init(folder: URL, find: @escaping Finder = DriveTimes.ask) {
        file = folder.appending(path: "drives.json")
        self.find = find
        known = (try? JSONDecoder().decode([String: Drive].self, from: Data(contentsOf: file))) ?? [:]
    }

    func drive(from: any Spot, to: any Spot) -> Drive? { known[Self.key(from, to)] }

    func isImpossible(from: any Spot, to: any Spot) -> Bool { impossible.contains(Self.key(from, to)) }

    /// Looks up the drives a trip still needs. Without a signal it tries again every so often, until cancelled.
    func fill(in stops: [any Spot], retryAfter: Duration = .seconds(30)) async {
        while true {
            let missing = zip(stops, stops.dropFirst()).filter { known[Self.key($0, $1)] == nil && !impossible.contains(Self.key($0, $1)) }
            var failed = false
            for (from, to) in missing {
                do {
                    let drive = try await find(from.coordinate, to.coordinate)
                    known[Self.key(from, to)] = drive
                    save()
                } catch let error as MKError where Self.meansNoRoad(error) {
                    impossible.insert(Self.key(from, to))
                } catch {
                    guard !Task.isCancelled else { return }
                    failed = true
                }
                guard !Task.isCancelled else { return }
            }
            isOffline = failed
            guard failed else { return }
            try? await Task.sleep(for: retryAfter)
            guard !Task.isCancelled else { return }
        }
    }

    /// Forgets every drive these routes don't have, so that a home address or a trip that was cleared leaves nothing behind.
    func keepOnly(_ routes: [[any Spot]]) {
        let used = Set(routes.flatMap { zip($0, $0.dropFirst()).map(Self.key) })
        impossible.formIntersection(used)
        guard known.keys.contains(where: { !used.contains($0) }) else { return }
        known = known.filter { used.contains($0.key) }
        save()
    }

    private func save() {
        // Only a convenience: whatever doesn't get saved is looked up again.
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(known).write(to: file, options: .atomic)
    }

    /// To about ten meters, so a stop that hasn't really moved keeps its drive.
    private static func key(_ from: any Spot, _ to: any Spot) -> String {
        String(format: "%.4f,%.4f>%.4f,%.4f", from.latitude, from.longitude, to.latitude, to.longitude)
    }

    // MARK: Asking Apple Maps

    /// Places cut off by water come back as a server failure, with the real reason only in the details.
    nonisolated static func meansNoRoad(_ error: MKError) -> Bool {
        error.code == .directionsNotFound || error.userInfo["MKErrorDirectionsErrorInfoKey"].map { "\($0)".contains("NOT_REACHABLE") } ?? false
    }

    nonisolated static func ask(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) async throws -> Drive {
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: from))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: to))
        request.transportType = .automobile
        guard let route = try await MKDirections(request: request).calculate().routes.first else { throw MKError(.directionsNotFound) }
        let points = Array(UnsafeBufferPointer(start: route.polyline.points(), count: route.polyline.pointCount))
        func short(_ degrees: Double) -> Double { (degrees * 100_000).rounded() / 100_000 }
        return Drive(seconds: route.expectedTravelTime, meters: route.distance,
                     line: simplified(points, within: 60).map { [short($0.coordinate.latitude), short($0.coordinate.longitude)] })
    }

    /// Leaves out points the line passes within so many meters of anyway. A day's drive comes with thousands.
    nonisolated static func simplified(_ points: [MKMapPoint], within meters: Double) -> [MKMapPoint] {
        guard points.count > 2 else { return points }
        let limit = meters * MKMapPointsPerMeterAtLatitude(points[0].coordinate.latitude)
        var keep = [Bool](repeating: false, count: points.count)
        (keep[0], keep[points.count - 1]) = (true, true)
        var parts = [(0, points.count - 1)]
        while let (first, last) = parts.popLast() {
            guard last - first > 1 else { continue }
            let (a, b) = (points[first], points[last])
            let (dx, dy) = (b.x - a.x, b.y - a.y)
            let length = dx * dx + dy * dy
            var (farthest, distance) = (first, -1.0)
            for i in first + 1 ..< last {
                let p = points[i]
                let t = length == 0 ? 0 : min(max(((p.x - a.x) * dx + (p.y - a.y) * dy) / length, 0), 1)
                let off = hypot(p.x - a.x - t * dx, p.y - a.y - t * dy)
                if off > distance { (farthest, distance) = (i, off) }
            }
            if distance > limit {
                keep[farthest] = true
                parts += [(first, farthest), (farthest, last)]
            }
        }
        return zip(points, keep).filter(\.1).map(\.0)
    }
}

extension Spot {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}

extension MKCoordinateRegion {
    /// The smallest area with every spot in it and some room around them. The whole country when there are none.
    init(around spots: [CLLocationCoordinate2D]) {
        guard let first = spots.first else {
            self = PlaceFinder.country
            return
        }
        var (south, north, west, east) = (first.latitude, first.latitude, first.longitude, first.longitude)
        for spot in spots {
            (south, north) = (min(south, spot.latitude), max(north, spot.latitude))
            (west, east) = (min(west, spot.longitude), max(east, spot.longitude))
        }
        self.init(center: CLLocationCoordinate2D(latitude: (south + north) / 2, longitude: (west + east) / 2),
                  span: MKCoordinateSpan(latitudeDelta: min(max((north - south) * 1.35, 1.5), 120), longitudeDelta: min(max((east - west) * 1.25, 1.5), 300)))
    }
}
