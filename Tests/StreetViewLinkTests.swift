import CoreLocation
import Testing

struct StreetViewLinkTests {
    @Test func googleLinkPointsAtTheSpot() {
        let link = StreetViewLink.google(at: CLLocationCoordinate2D(latitude: 38.4862, longitude: -109.7405))
        #expect(link.absoluteString == "https://www.google.com/maps/@?api=1&map_action=pano&viewpoint=38.486200,-109.740500")
    }
}
