import CoreLocation
import Testing

struct PlaceFinderTests {
    private let wendover = CLLocationCoordinate2D(latitude: 40.7370, longitude: -114.0375)

    @Test func addressDecidesTheStateNearABorder() {
        // Wendover, Utah sits right against West Wendover, Nevada.
        #expect(PlaceFinder.home(country: "US", area: "UT", at: wendover)?.code == "UT")
        #expect(PlaceFinder.home(country: "US", area: "NV", at: wendover)?.code == "NV")
    }

    @Test func outlinesDecideWhenThereIsNoAddress() {
        let moab = CLLocationCoordinate2D(latitude: 38.5733, longitude: -109.5498)
        #expect(PlaceFinder.home(country: "US", area: nil, at: moab)?.code == "UT")
        #expect(PlaceFinder.home(country: nil, area: nil, at: moab)?.code == "UT")
    }

    @Test func otherCountriesAreLeftOut() {
        // Niagara Falls, Ontario is close enough to New York to pass on distance alone.
        let ontario = CLLocationCoordinate2D(latitude: 43.0896, longitude: -79.0849)
        #expect(PlaceFinder.home(country: "CA", area: "ON", at: ontario) == nil)
        #expect(PlaceFinder.home(country: "US", area: "PR", at: CLLocationCoordinate2D(latitude: 18.4, longitude: -66.1)) == nil)
    }

    @Test func statesMatchByNameOrCode() {
        #expect(PlaceFinder.states(matching: "uta").map(\.code) == ["UT"])
        #expect(PlaceFinder.states(matching: "PA").map(\.code) == ["PA"])
        #expect(PlaceFinder.states(matching: "new").map(\.code) == ["NH", "NJ", "NM", "NY"])
        #expect(PlaceFinder.states(matching: "u").isEmpty)
        #expect(PlaceFinder.states(matching: "Virginia Beach").isEmpty)
    }

    @Test func repeatsAreDropped() throws {
        let utah = try #require(StateAtlas.shared["UT"])
        func place(_ name: String, _ latitude: Double) -> FoundPlace {
            FoundPlace(name: name, address: "", coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: -109.5), state: utah)
        }
        let kept = PlaceFinder.withoutRepeats([place("KOA", 38.5), place("KOA", 38.501), place("KOA", 38.6), place("Hilton", 38.5)])
        #expect(kept.map(\.name) == ["KOA", "KOA", "Hilton"])
    }

    @Test(arguments: [
        ("Springfield, IL", "United States"), ("Yellowstone Lake", "Teton County, WY, United States"),
        ("Yellowstone National Park", "WY  82414"), ("Moab, UT", ""), ("New York, NY", "United States"),
    ])
    func suggestionsInTheUSAreKept(title: String, subtitle: String) {
        #expect(PlaceFinder.isInUS(title, subtitle))
    }

    @Test(arguments: [
        ("Toronto, ON", "Canada"), ("Koa", "Djenné, Mali"), ("Perth, WA", "Australia"), ("Moab Lake", "Jasper Park AB, Canada"),
        ("Utah", "United States"), ("United States", ""), ("KOA", "Search Nearby"),
    ])
    func otherSuggestionsAreLeftOut(title: String, subtitle: String) {
        #expect(!PlaceFinder.isInUS(title, subtitle))
    }

    @Test func suggestionTextGivesTheState() {
        #expect(PlaceFinder.state(of: "Yellowstone National Park", "Cody, WY  82414, United States")?.code == "WY")
        #expect(PlaceFinder.state(of: "West Yellowstone, MT", "United States")?.code == "MT")
        #expect(PlaceFinder.state(of: "Ohio River", "United States") == nil)
        #expect(PlaceFinder.state(of: "Perth, WA", "Australia") == nil)
    }

    @Test func resultsLeaveOutTheCountry() {
        #expect(PlaceFinder.withoutCountry("3101 Bass Pro Dr, Columbia, MO  65202, United States") == "3101 Bass Pro Dr, Columbia, MO 65202")
        #expect(PlaceFinder.withoutCountry("United States") == "")
        #expect(PlaceFinder.withoutCountry("") == "")
    }
}
