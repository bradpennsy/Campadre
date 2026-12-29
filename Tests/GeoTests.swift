import CoreLocation
import MapKit
import SwiftUI
import Testing

struct GeoTests {
    let atlas = StateAtlas.shared
    private func at(_ lat: Double, _ lon: Double, viewing: String? = nil) -> String? {
        atlas.state(at: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                    viewing: viewing.flatMap { atlas[$0] })?.code
    }

    @Test func hasFiftyStatesAndDC() {
        #expect(atlas.states.count == 51)
        #expect(Set(atlas.states.map(\.code)).count == 51)
        #expect(atlas["PR"] == nil)
    }

    @Test(arguments: [
        (38.573, -109.549, "UT"), (36.170, -115.140, "NV"), (38.907, -77.037, "DC"), (41.824, -71.413, "RI"),
        (61.218, -149.900, "AK"), (21.307, -157.858, "HI"), (46.547, -87.395, "MI"), (42.331, -83.046, "MI"),
        (24.555, -81.780, "FL"), (39.158, -75.524, "DE"), (47.608, -122.335, "WA"), (44.311, -69.780, "ME"),
    ])
    func citiesFallInTheirStates(lat: Double, lon: Double, code: String) {
        #expect(at(lat, lon) == code)
    }

    /// Real campgrounds on islands, where a simplified outline is most likely to be missing or off.
    @Test(arguments: [
        ("Dry Tortugas", 24.628, -82.873, "FL"), ("Santa Cruz Island", 34.019, -119.683, "CA"),
        ("Isle Royale", 48.146, -88.484, "MI"), ("Cumberland Island", 30.763, -81.464, "GA"),
        ("Assateague", 38.206, -75.156, "MD"), ("Block Island", 41.172, -71.578, "RI"),
        ("Stockton Island", 46.914, -90.550, "WI"), ("Ocracoke", 35.126, -75.922, "NC"),
        ("Isle au Haut", 44.026, -68.653, "ME"), ("San Juan Island", 48.517, -123.152, "WA"),
        ("Padre Island", 27.478, -97.281, "TX"), ("Molokai", 21.177, -157.005, "HI"), ("Kodiak", 57.790, -152.400, "AK"),
        ("Bahia Honda", 24.656, -81.278, "FL"), ("Ship Island", 30.212, -88.972, "MS"),
        ("Boston Harbor", 42.313, -70.930, "MA"), ("South Bass Island", 41.643, -82.837, "OH"),
    ])
    func islandCampgroundsAreRecognized(name: String, lat: Double, lon: Double, code: String) {
        #expect(at(lat, lon, viewing: code) == code, "\(name)")
    }

    @Test func borderSpotsPreferTheStateBeingViewed() {
        // About 1 km into Nevada from Wendover, Utah.
        #expect(at(40.738, -114.055) == "NV")
        #expect(at(40.738, -114.055, viewing: "UT") == "UT")
        // Well inside Nevada: viewing Utah doesn't claim it.
        #expect(at(36.170, -115.140, viewing: "UT") == "NV")
    }

    @Test func openOceanAndOtherCountriesAreNoState() {
        #expect(at(30, -50) == nil)
        #expect(at(51.05, -114.07) == nil)
        #expect(at(30, -50, viewing: "FL") == nil)
    }

    @Test func regionsFitTheirStates() throws {
        let alaska = try #require(atlas["AK"]).region
        #expect((-165 ... -145).contains(alaska.center.longitude))
        #expect(alaska.span.longitudeDelta < 65)
        let hawaii = try #require(atlas["HI"]).region
        #expect((-158.5 ... -156.5).contains(hawaii.center.longitude))
        for state in atlas.states {
            #expect(CLLocationCoordinate2DIsValid(state.region.center), "\(state.code)")
        }
    }

    @Test func insetsStayClearOfTheLower48() throws {
        let ak = try #require(atlas["AK"]).mapPath.boundingRect
        let hi = try #require(atlas["HI"]).mapPath.boundingRect
        #expect(!ak.intersects(hi))
        for state in atlas.states where !["AK", "HI"].contains(state.code) {
            #expect(!state.mapPath.cgPath.intersects(try #require(atlas["AK"]).mapPath.cgPath), "\(state.code)")
            #expect(!state.mapPath.cgPath.intersects(try #require(atlas["HI"]).mapPath.cgPath), "\(state.code)")
        }
        #expect(CGRect(x: -0.001, y: -0.001, width: 1.002, height: 1.002).contains(ak.union(hi)))
    }

    @Test func everyStateIsFoundUnderTheMouse() {
        for state in atlas.states {
            #expect(atlas.state(atMapPoint: state.labelPoint)?.code == state.code, "\(state.code)")
        }
        // Open water off the Southeast, and outside the map entirely.
        #expect(atlas.state(atMapPoint: CGPoint(x: 0.97, y: 0.6)) == nil)
        #expect(atlas.state(atMapPoint: CGPoint(x: -1, y: -1)) == nil)
    }

    @Test func mapIsTheRightWayUp() throws {
        func center(_ code: String) throws -> CGPoint {
            let b = try #require(atlas[code]).mapPath.boundingRect
            return CGPoint(x: b.midX, y: b.midY)
        }
        #expect(try center("ME").x > center("WA").x)
        #expect(try center("TX").y > center("ND").y)
    }

    @Test func hawaiiCanBeClickedBetweenItsIslands() throws {
        let hawaii = try #require(atlas["HI"])
        let box = hawaii.mapPath.boundingRect
        let sea = CGPoint(x: box.midX, y: box.midY)
        #expect(!hawaii.mapPath.contains(sea))
        #expect(atlas.state(atMapPoint: sea)?.code == "HI")
        // The larger area doesn't take anything from another state.
        let area = hawaii.clickArea.boundingRect
        for x in stride(from: area.minX, through: area.maxX, by: 0.001) {
            for y in stride(from: area.minY, through: area.maxY, by: 0.001) {
                let owner = atlas.states.first { $0.code != "HI" && $0.mapPath.contains(CGPoint(x: x, y: y)) }
                #expect(owner == nil, "\(owner?.name ?? "") at \(x), \(y)")
            }
        }
    }

    @Test(arguments: [("KS", "NE", "OK", "CO", "MO"), ("CO", "WY", "NM", "UT", "KS"), ("TN", "KY", "AL", "AR", "NC")])
    func arrowKeysGoToTheStateNextDoor(from: String, up: String, down: String, left: String, right: String) throws {
        let state = try #require(atlas[from])
        #expect(atlas.neighbor(of: state, toward: .up)?.code == up)
        #expect(atlas.neighbor(of: state, toward: .down)?.code == down)
        #expect(atlas.neighbor(of: state, toward: .left)?.code == left)
        #expect(atlas.neighbor(of: state, toward: .right)?.code == right)
    }

    @Test func arrowKeysCanReachEveryState() throws {
        var reached: Set<String> = ["KS"], edge = [try #require(atlas["KS"])]
        while let state = edge.popLast() {
            for direction in [MoveCommandDirection.up, .down, .left, .right] {
                if let next = atlas.neighbor(of: state, toward: direction), reached.insert(next.code).inserted { edge.append(next) }
            }
        }
        #expect(Set(atlas.states.map(\.code)).subtracting(reached) == [])
    }
}
