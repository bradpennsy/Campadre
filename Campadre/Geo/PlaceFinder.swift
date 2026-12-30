import CoreLocation
import MapKit

/// A search result, with the state it is in.
struct FoundPlace: Identifiable {
    let id = UUID()
    let name: String
    let address: String
    let coordinate: CLLocationCoordinate2D
    let state: USState
}

extension StartPoint {
    init(_ place: FoundPlace) {
        self.init(name: place.name, address: PlaceFinder.withoutCountry(place.address), latitude: place.coordinate.latitude, longitude: place.coordinate.longitude)
    }
}

/// Finds places with Apple's map search, in one state or across the country.
enum PlaceFinder {
    /// The 48 states. Alaska and Hawaii are found by the search that only favors this area.
    static let country = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 39.5, longitude: -98.35),
                                                    span: MKCoordinateSpan(latitudeDelta: 26, longitudeDelta: 60))

    /// Places in the given state only, or anywhere in the US when there is no state.
    ///
    /// Each search asks Apple two ways, because either one alone can miss nearly everything.
    static func places(matching text: String, in state: USState?) async throws -> [FoundPlace] {
        async let first = attempt(text, region: state?.region ?? country, required: state != nil)
        async let second = attempt(state.map { "\(text), \($0.name)" } ?? text, region: state?.region ?? country, required: true)
        let answers = await [first, second]
        let items = answers.compactMap { try? $0.get() }
        // One of the two failing is fine; both failing means search is down.
        if items.isEmpty { _ = try answers[0].get() }

        return withoutRepeats(items.joined().compactMap { found($0, named: text) }.filter { state == nil || $0.state.code == state?.code })
    }

    /// Places in one area, whichever states it covers.
    static func places(matching text: String, near area: MKCoordinateRegion) async throws -> [FoundPlace] {
        withoutRepeats(try await attempt(text, region: area, required: true).get().compactMap { found($0, named: text) })
    }

    /// Nil when the item is outside the US, or is a state itself, which is not somewhere to put a pin.
    static func found(_ item: MKMapItem, named name: String) -> FoundPlace? {
        let mark = item.placemark
        guard let home = home(country: mark.isoCountryCode, area: mark.administrativeArea, at: mark.coordinate),
              !(item.name == home.name && mark.locality == nil)
        else { return nil }
        return FoundPlace(name: item.name ?? name, address: mark.title ?? home.name, coordinate: mark.coordinate, state: home)
    }

    /// States whose name starts with the text, or whose two-letter code it is.
    static func states(matching text: String) -> [USState] {
        guard text.count >= 2 else { return [] }
        return StateAtlas.shared.states.filter {
            $0.code.caseInsensitiveCompare(text) == .orderedSame
                || $0.name.range(of: text, options: [.caseInsensitive, .anchored]) != nil
        }
    }

    /// The state a result is in. Its address settles it; the outlines are for results without one, such as rivers.
    static func home(country: String?, area: String?, at point: CLLocationCoordinate2D) -> USState? {
        guard country == nil || country == "US" else { return nil }
        return area.flatMap { StateAtlas.shared[$0] } ?? StateAtlas.shared.state(at: point)
    }

    /// Drops later results with the same name within half a kilometer of an earlier one.
    static func withoutRepeats(_ places: [FoundPlace]) -> [FoundPlace] {
        places.reduce(into: []) { kept, place in
            let here = CLLocation(latitude: place.coordinate.latitude, longitude: place.coordinate.longitude)
            let isRepeat = kept.contains {
                $0.name == place.name
                    && here.distance(from: CLLocation(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude)) < 500
            }
            if !isRepeat { kept.append(place) }
        }
    }

    private static func attempt(_ text: String, region: MKCoordinateRegion, required: Bool) async -> Result<[MKMapItem], Error> {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        request.region = region
        request.regionPriority = required ? .required : .default
        do {
            return .success(try await MKLocalSearch(request: request).start().mapItems)
        } catch let error as MKError where error.code == .placemarkNotFound {
            return .success([])
        } catch {
            return .failure(error)
        }
    }
}
