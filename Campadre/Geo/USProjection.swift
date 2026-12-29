import CoreGraphics
import Foundation

/// The familiar US wall-map layout: an Albers equal-area map of the lower 48,
/// with Alaska (drawn at 35% scale) and Hawaii moved to the lower left.
struct USProjection {
    private let n: Double, c: Double, r0: Double
    private let rotation: Double, scale: Double
    private let origin: (x: Double, y: Double)
    private let offset: (x: Double, y: Double)

    static let lower48 = USProjection(parallels: (29.5, 45.5), rotation: 96, center: (-0.6, 38.7), scale: 1, offset: (0, 0))
    static let alaska = USProjection(parallels: (55, 65), rotation: 154, center: (-2, 58.5), scale: 0.35, offset: (-0.307, 0.201))
    static let hawaii = USProjection(parallels: (8, 18), rotation: 157, center: (-3, 19.9), scale: 1, offset: (-0.205, 0.212))

    static func forState(_ code: String) -> USProjection {
        switch code {
        case "AK": alaska
        case "HI": hawaii
        default: lower48
        }
    }

    private init(parallels: (Double, Double), rotation: Double, center: (Double, Double), scale: Double,
                 offset: (x: Double, y: Double)) {
        let s0 = sin(parallels.0 * .pi / 180), s1 = sin(parallels.1 * .pi / 180)
        n = (s0 + s1) / 2
        c = 1 + s0 * (2 * n - s0)
        r0 = c.squareRoot() / n
        self.rotation = rotation
        self.scale = scale
        self.offset = offset
        origin = Self.raw(center.0, center.1, n: n, c: c, r0: r0)
    }

    private static func raw(_ lambda: Double, _ phi: Double, n: Double, c: Double, r0: Double) -> (x: Double, y: Double) {
        let r = (c - 2 * n * sin(phi * .pi / 180)).squareRoot() / n
        let angle = n * lambda * .pi / 180
        return (r * sin(angle), r0 - r * cos(angle))
    }

    /// Longitude and latitude to a point with y pointing down.
    func project(lon: Double, lat: Double) -> CGPoint {
        // Keeps the Aleutians, which sit past the date line, attached to the rest of Alaska.
        let lambda = (lon + rotation + 540).truncatingRemainder(dividingBy: 360) - 180
        let p = Self.raw(lambda, lat, n: n, c: c, r0: r0)
        return CGPoint(x: (p.x - origin.x) * scale + offset.x, y: -(p.y - origin.y) * scale + offset.y)
    }
}
