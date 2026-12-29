import CoreLocation
import Foundation

enum StreetViewLink {
    /// Google's street-level view nearest a spot, for the web browser. Needs no account or key.
    static func google(at spot: CLLocationCoordinate2D) -> URL {
        var link = URLComponents(string: "https://www.google.com/maps/@")!
        link.queryItems = [
            URLQueryItem(name: "api", value: "1"),
            URLQueryItem(name: "map_action", value: "pano"),
            URLQueryItem(name: "viewpoint", value: String(format: "%.6f,%.6f", spot.latitude, spot.longitude)),
        ]
        return link.url!
    }
}
