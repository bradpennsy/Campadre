import CoreLocation
import Foundation

/// The TopoJSON format: borders are stored once as "arcs" and shared between neighbors.
struct Topology: Decodable {
    typealias Ring = [CLLocationCoordinate2D]

    struct Transform: Decodable { let scale: [Double], translate: [Double] }
    struct Objects: Decodable { let states: Collection }
    struct Collection: Decodable { let geometries: [Geometry] }
    struct Properties: Decodable { let name: String }

    struct Geometry: Decodable {
        let id: String
        let properties: Properties
        /// Polygons, each made of rings, each made of arc numbers.
        let polygons: [[[Int]]]

        enum CodingKeys: String, CodingKey { case id, properties, type, arcs }

        init(from decoder: any Decoder) throws {
            let box = try decoder.container(keyedBy: CodingKeys.self)
            id = try box.decode(String.self, forKey: .id)
            properties = try box.decode(Properties.self, forKey: .properties)
            if try box.decode(String.self, forKey: .type) == "Polygon" {
                polygons = [try box.decode([[Int]].self, forKey: .arcs)]
            } else {
                polygons = try box.decode([[[Int]]].self, forKey: .arcs)
            }
        }
    }

    let transform: Transform
    let objects: Objects
    let arcs: [[[Int]]]

    func decodedArcs() -> [Ring] {
        arcs.map { arc in
            var x = 0, y = 0
            return arc.map { step in
                x += step[0]
                y += step[1]
                return CLLocationCoordinate2D(latitude: Double(y) * transform.scale[1] + transform.translate[1],
                                              longitude: Double(x) * transform.scale[0] + transform.translate[0])
            }
        }
    }

    static func join(_ indexes: [Int], _ arcs: [Ring]) -> Ring {
        var ring: Ring = []
        for index in indexes {
            // A negative index means the shared border runs the other way.
            let arc = index >= 0 ? arcs[index] : arcs[~index].reversed()
            ring.append(contentsOf: arc.dropFirst(ring.isEmpty ? 0 : 1))
        }
        return ring
    }
}
