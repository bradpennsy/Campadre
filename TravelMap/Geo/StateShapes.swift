import CoreGraphics
import CoreLocation
import Foundation
import MapKit
import SwiftUI

struct USState: Identifiable, Sendable {
    typealias Ring = [CLLocationCoordinate2D]

    let code: String
    let name: String
    /// Each polygon is an outer ring followed by any holes.
    let polygons: [[Ring]]
    /// The state on the US map, in a 1-wide coordinate space with its top-left at zero.
    let mapPath: Path
    /// Center of the state's largest piece on the US map, where its label goes.
    let labelPoint: CGPoint
    /// What the zoomed-in map should show.
    let region: MKCoordinateRegion

    var id: String { code }

    /// Where a click counts as this state. Hawaii's islands are too small to aim for, so the sea between them counts too.
    var clickArea: Path {
        code == "HI" ? Path(mapPath.boundingRect.insetBy(dx: -0.01, dy: -0.014)) : mapPath
    }

    func contains(_ point: CLLocationCoordinate2D) -> Bool {
        polygons.contains { rings in
            // Even-odd across all rings, so holes count as outside.
            rings.reduce(false) { $0 != Self.ring($1, contains: point) }
        }
    }

    /// Distance to the nearest part of the outline, in km. Accurate at the short range it is used for.
    func distanceToOutline(from point: CLLocationCoordinate2D) -> Double {
        let kmPerLat = 111.2, kmPerLon = 111.2 * cos(point.latitude * .pi / 180)
        var best = Double.infinity
        for ring in polygons.joined() {
            for (a, b) in zip(ring, ring.dropFirst()) {
                let ax = (a.longitude - point.longitude) * kmPerLon, ay = (a.latitude - point.latitude) * kmPerLat
                let bx = (b.longitude - point.longitude) * kmPerLon, by = (b.latitude - point.latitude) * kmPerLat
                let dx = bx - ax, dy = by - ay
                let length = dx * dx + dy * dy
                let t = length == 0 ? 0 : max(0, min(1, -(ax * dx + ay * dy) / length))
                best = min(best, hypot(ax + t * dx, ay + t * dy))
            }
        }
        return best
    }

    private static func ring(_ ring: Ring, contains p: CLLocationCoordinate2D) -> Bool {
        var inside = false
        for (a, b) in zip(ring, ring.dropFirst()) where (a.latitude > p.latitude) != (b.latitude > p.latitude) {
            let x = a.longitude + (p.latitude - a.latitude) / (b.latitude - a.latitude) * (b.longitude - a.longitude)
            if p.longitude < x { inside.toggle() }
        }
        return inside
    }
}

/// The 50 states and DC, read from the bundled US Census outlines.
struct StateAtlas: Sendable {
    static let shared = StateAtlas()

    let states: [USState]
    /// Height of the whole US map when it is 1 wide.
    let mapHeight: CGFloat
    private let byCode: [String: USState]

    /// How far past a simplified outline a spot can be and still count as in the state.
    static let toleranceKm = 3.0

    subscript(code: String) -> USState? { byCode[code] }

    /// The state drawn at a point on the US map, in the same 1-wide space as `mapPath`.
    func state(atMapPoint point: CGPoint) -> USState? {
        states.first { $0.clickArea.contains(point) }
    }

    /// The next state over on the US map, for moving around with the arrow keys. Nil at the edge.
    func neighbor(of state: USState, toward direction: MoveCommandDirection) -> USState? {
        let from = state.labelPoint
        /// How far a state is, counting sideways distance double. Nil if it isn't on that side.
        func distance(_ other: USState) -> CGFloat? {
            let dx = other.labelPoint.x - from.x, dy = other.labelPoint.y - from.y
            let (along, aside): (CGFloat, CGFloat) = switch direction {
            case .left: (-dx, dy)
            case .right: (dx, dy)
            case .up: (-dy, dx)
            case .down: (dy, dx)
            @unknown default: (0, 0)
            }
            return along > abs(aside) * 0.5 && along > 0 ? along + 2 * abs(aside) : nil
        }
        return states.filter { $0.code != state.code }
            .compactMap { other in distance(other).map { (other, $0) } }
            .min { $0.1 < $1.1 }?.0
    }

    /// The state a spot belongs to. Near a border, the state being viewed wins.
    func state(at point: CLLocationCoordinate2D, viewing: USState? = nil) -> USState? {
        if let viewing, viewing.contains(point) || viewing.distanceToOutline(from: point) <= Self.toleranceKm {
            return viewing
        }
        if let match = states.first(where: { $0.contains(point) }) { return match }
        return states.map { ($0, $0.distanceToOutline(from: point)) }
            .filter { $0.1 <= Self.toleranceKm }
            .min { $0.1 < $1.1 }?.0
    }

    private init() {
        guard let url = Bundle(for: BundleToken.self).url(forResource: "states-10m", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let topology = try? JSONDecoder().decode(Topology.self, from: data)
        else { fatalError("The state outlines are missing from the app.") }

        let arcs = topology.decodedArcs()
        let shapes = topology.objects.states.geometries.compactMap { geometry -> (code: String, name: String, polygons: [[USState.Ring]])? in
            guard let code = Self.postalCodes[geometry.id] else { return nil }
            return (code, geometry.properties.name, geometry.polygons.map { $0.map { Topology.join($0, arcs) } })
        }

        let raw = shapes.map { Self.path(for: $0.polygons, code: $0.code) }
        let bounds = raw.map(\.boundingRect).reduce(CGRect.null) { $0.union($1) }
        let fit = CGAffineTransform(scaleX: 1 / bounds.width, y: 1 / bounds.width)
            .translatedBy(x: -bounds.minX, y: -bounds.minY)

        let built = zip(shapes, raw).map { shape, path in
            USState(code: shape.code, name: shape.name, polygons: shape.polygons,
                    mapPath: path.applying(fit),
                    labelPoint: Self.labelPoint(for: shape.polygons, code: shape.code).applying(fit),
                    region: Self.region(for: shape.polygons, code: shape.code))
        }
        states = built.sorted { $0.name < $1.name }
        mapHeight = bounds.height / bounds.width
        byCode = Dictionary(uniqueKeysWithValues: built.map { ($0.code, $0) })
    }

    // MARK: Building shapes

    /// Hawaii's chain runs 1,000 miles past Kauai to uninhabited specks; the map and zoom use the main islands.
    private static func isMainPart(_ polygon: [USState.Ring], code: String) -> Bool {
        code != "HI" || (polygon[0].map(\.longitude).min() ?? 0) > -161
    }

    private static func path(for polygons: [[USState.Ring]], code: String) -> Path {
        let projection = USProjection.forState(code)
        var path = Path()
        for polygon in polygons where isMainPart(polygon, code: code) {
            for ring in polygon {
                path.addLines(ring.map { projection.project(lon: $0.longitude, lat: $0.latitude) })
                path.closeSubpath()
            }
        }
        return path
    }

    /// Area-weighted center of the state's largest polygon.
    private static func labelPoint(for polygons: [[USState.Ring]], code: String) -> CGPoint {
        let projection = USProjection.forState(code)
        var best = (area: 0.0, center: CGPoint.zero)
        for polygon in polygons where isMainPart(polygon, code: code) {
            let points = polygon[0].map { projection.project(lon: $0.longitude, lat: $0.latitude) }
            var area = 0.0, x = 0.0, y = 0.0
            for (a, b) in zip(points, points.dropFirst()) {
                let cross = a.x * b.y - b.x * a.y
                area += cross
                x += (a.x + b.x) * cross
                y += (a.y + b.y) * cross
            }
            if abs(area) > best.area { best = (abs(area), CGPoint(x: x / (3 * area), y: y / (3 * area))) }
        }
        return best.center
    }

    private static func region(for polygons: [[USState.Ring]], code: String) -> MKCoordinateRegion {
        let points = polygons.filter { isMainPart($0, code: code) }.flatMap { $0[0] }
        // Alaska's far islands have positive longitudes; shift them so the state is one piece.
        let lons = points.map { $0.longitude > 0 ? $0.longitude - 360 : $0.longitude }
        let lats = points.map(\.latitude)
        let (west, east, south, north) = (lons.min()!, lons.max()!, lats.min()!, lats.max()!)
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (south + north) / 2, longitude: (west + east) / 2),
            span: MKCoordinateSpan(latitudeDelta: (north - south) * 1.1, longitudeDelta: (east - west) * 1.1))
    }

    private static let postalCodes = [
        "01": "AL", "02": "AK", "04": "AZ", "05": "AR", "06": "CA", "08": "CO", "09": "CT", "10": "DE", "11": "DC",
        "12": "FL", "13": "GA", "15": "HI", "16": "ID", "17": "IL", "18": "IN", "19": "IA", "20": "KS", "21": "KY",
        "22": "LA", "23": "ME", "24": "MD", "25": "MA", "26": "MI", "27": "MN", "28": "MS", "29": "MO", "30": "MT",
        "31": "NE", "32": "NV", "33": "NH", "34": "NJ", "35": "NM", "36": "NY", "37": "NC", "38": "ND", "39": "OH",
        "40": "OK", "41": "OR", "42": "PA", "44": "RI", "45": "SC", "46": "SD", "47": "TN", "48": "TX", "49": "UT",
        "50": "VT", "51": "VA", "53": "WA", "54": "WV", "55": "WI", "56": "WY",
    ]
}

private final class BundleToken {}
