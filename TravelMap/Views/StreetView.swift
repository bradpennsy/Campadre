import MapKit
import SwiftUI

/// Street-level pictures of a pin: Apple's here in the app where it has them, and a button for Google's.
struct StreetView: View {
    let latitude: Double
    let longitude: Double

    @State private var scene: MKLookAroundScene?
    @State private var status = Status.looking

    private enum Status { case looking, found, none, failed }

    private var spot: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Group {
                switch status {
                case .looking: Text("Looking for pictures…")
                case .found:
                    LookAroundPreview(scene: $scene)
                        .frame(height: 150)
                        .clipShape(.rect(cornerRadius: 8))
                case .none: Text("Apple has no street view here. Google might.")
                case .failed: Text("Street view couldn't load. Check your internet connection.")
                }
            }
            .note()
            .fixedSize(horizontal: false, vertical: true)

            Link(destination: StreetViewLink.google(at: spot)) {
                Label("Open in Google Street View", systemImage: "arrow.up.right.square")
            }
            .help("Opens in your web browser and sends this spot's location to Google")
        }
        // Runs again whenever the pin moves.
        .task(id: [latitude, longitude]) {
            status = .looking
            scene = nil
            do {
                let found = try await MKLookAroundSceneRequest(coordinate: spot).scene
                guard !Task.isCancelled else { return }
                scene = found
                status = found == nil ? .none : .found
            } catch {
                guard !Task.isCancelled else { return }
                status = .failed
            }
        }
    }
}
