import MapKit
import SwiftUI

/// The trip on a real map: its route and stops, with a panel for the one that's picked.
struct TripView: View {
    /// Search results drop down over the message at the top, so it hides meanwhile.
    let isSearching: Bool
    /// Goes to the state map with a pin open.
    let open: (Place) -> Void

    @Environment(TravelStore.self) private var store
    @Environment(TripPlanner.self) private var planner
    @AppStorage(PreferenceKey.mapStyle) private var mapStyle = StateMapStyle.standard
    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard
    @State private var camera = MapCameraPosition.region(PlaceFinder.country)
    @State private var visible: MKCoordinateRegion?

    var body: some View {
        HStack(spacing: 0) {
            // Maps run on under the toolbar and sidebar unless clipped, which muddies the text there.
            map.clipped()
                .overlay(alignment: .top) { if !isSearching { banner } }
                .overlay(alignment: .topTrailing) { overviewButton }
            if planner.draft != nil || planner.selected != nil {
                Divider()
                StopEditor(open: open)
                    .frame(width: 300 + textSize.extraWidth)
                    // Typing in one stop must not carry over to the next.
                    .id(planner.draft?.id ?? planner.selection)
            }
        }
        .text(.body)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { showTrip(animated: false) }
        .onChange(of: planner.overviews) { showTrip() }
        .onChange(of: planner.between) { if let gap = planner.between { show(gap.halfway, meters: 160_000) } }
        .onChange(of: planner.look?.center.latitude) {
            guard let look = planner.look else { return }
            withAnimation { camera = .region(look) }
            planner.look = nil
        }
        .onChange(of: planner.start) { showTrip() }
        .onChange(of: planner.selection) { showSelection() }
        .onChange(of: planner.draft?.id) { if let draft = planner.draft { reveal(draft.coordinate) } }
        .task(id: spots) { await planner.drives.fill(in: planner.route) }
        .alert("Add this new stop to your trip?", isPresented: Binding(get: { planner.afterDraft != nil }, set: { if !$0 { planner.afterDraft = nil } }), presenting: planner.afterDraft) { next in
            Button("Add Stop") {
                planner.saveDraft()
                next()
            }
            Button("Don't Add", role: .destructive) {
                planner.dropDraft()
                next()
            }
            Button("Keep Editing", role: .cancel) {}
        } message: { _ in
            Text("If you don't add it, what you entered will be lost.")
        }
    }

    /// Where the trip goes, in order. New drives are looked up when this changes.
    private var spots: [[Double]] { planner.route.map { [$0.latitude, $0.longitude] } }

    // MARK: Map

    private var map: some View {
        MapReader { proxy in
            Map(position: $camera) {
                let days = planner.plan?.days ?? []
                if let start = planner.start {
                    if let first = days.first { route(start, first) }
                    Annotation(planner.title(of: start), coordinate: start.coordinate) {
                        Button { planner.editTrip() } label: {
                            Image(systemName: start.icon(home: store.data.home)).font(.system(size: 12)).foregroundStyle(Color.note).frame(width: 22, height: 22).modifier(Disc(isPicked: false))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(planner.title(of: start)), where this trip starts")
                    }
                }
                ForEach(Array(zip(days, days.dropFirst())), id: \.1.id) { from, to in route(from.stop, to) }
                ForEach(planner.trip?.maybe ?? []) { stop in
                    Annotation(planner.title(of: stop), coordinate: stop.coordinate) {
                        pin(stop) { Image(systemName: "star.fill").font(.system(size: 11)).foregroundStyle(Color.note).frame(width: 20, height: 20) }
                    }
                }
                ForEach(days) { day in
                    Annotation(planner.title(of: day.stop), coordinate: day.stop.coordinate) {
                        pin(day.stop) { badge(day.stop, size: 28) }
                    }
                }
                if let draft = planner.draft {
                    Annotation(draft.name, coordinate: draft.coordinate) {
                        badge(draft, size: 34).modifier(Disc(isPicked: true)).accessibilityLabel("New stop")
                    }
                }
            }
            .mapStyle(mapStyle.tripStyle)
            .mapControls {
                MapScaleView()
                MapZoomStepper()
            }
            .onMapCameraChange { visible = $0.region }
            // Window coordinates, because the toolbar shifts the map's own.
            .onTapGesture(coordinateSpace: .global) { point in
                if let spot = proxy.convert(point, from: .global) { clicked(spot) }
            }
        }
    }

    /// Solid once driven, dotted while still ahead. A thin straight line stands in until the road is known.
    @MapContentBuilder private func route(_ from: any Spot, _ to: Itinerary.Day) -> some MapContent {
        if let drive = planner.drives.drive(from: from, to: to.stop), drive.line.count > 1 {
            MapPolyline(coordinates: drive.coordinates)
                .stroke(.blue, style: StrokeStyle(lineWidth: to.stop.isMade ? 4.5 : 4, lineCap: .round, lineJoin: .round, dash: to.stop.isMade ? [] : [0.5, 8]))
        } else {
            MapPolyline(coordinates: [from.coordinate, to.stop.coordinate])
                .stroke(.gray, style: StrokeStyle(lineWidth: 1.5, dash: [4, 5]))
        }
    }

    private func badge(_ stop: Stop, size: CGFloat) -> StopBadge {
        StopBadge(stop: stop, type: stop.typeID.flatMap(store.data.type), size: size)
    }

    /// A button, because a tap gesture on something in a map can miss its clicks.
    private func pin(_ stop: Stop, @ViewBuilder _ content: () -> some View) -> some View {
        let isPicked = planner.selection == stop.id && planner.draft == nil
        return Button { planner.select(stop.id) } label: { content().modifier(Disc(isPicked: isPicked)) }
            .buttonStyle(.plain)
            .accessibilityLabel(planner.title(of: stop))
    }

    @ViewBuilder private var banner: some View {
        if planner.isPlacing, planner.trip != nil, planner.draft == nil {
            MapBanner {
                Text(planner.between.map { "To stop between \(planner.title(of: $0.from)) and \(planner.title(of: $0.to)), click a spot or search nearby, such as “campground”." }
                     ?? "Click where you want to stop, or search for it at the top.")
                    .fixedSize(horizontal: false, vertical: true)
                Button(sized: "Cancel") {
                    planner.stopPlacing()
                    showTrip()
                }
                .keyboardShortcut(.cancelAction)
            }
        } else if let notice = planner.notice, notice.undoes == nil || notice.undoes == store.history.undos.last?.id {
            MapBanner {
                Text(notice.text).fixedSize(horizontal: false, vertical: true)
                if notice.undoes != nil { Button(sized: "Undo") { store.history.undo() } }
                Button("Close", systemImage: "xmark") { planner.notice = nil }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
            }
        }
    }

    @ViewBuilder private var overviewButton: some View {
        if let trip = planner.trip, !trip.stops.isEmpty {
            Button("Show Whole Trip", systemImage: "arrow.down.right.and.arrow.up.left") { showTrip() }
                .labelStyle(.iconOnly)
                .help("Show the whole trip")
                .padding(12)
        }
    }

    // MARK: Actions

    /// With a saved stop open, a click on the map only closes it. Otherwise it's a new stop's spot.
    private func clicked(_ spot: CLLocationCoordinate2D) {
        guard planner.trip != nil else { return }
        if planner.draft == nil, planner.selected != nil { return planner.select(nil) }
        guard let state = StateAtlas.shared.state(at: spot) else {
            planner.notice = .init(text: "That spot isn't in a US state, so the stop \(planner.draft == nil ? "wasn't added" : "didn't move").")
            planner.stopPlacing()
            return
        }
        planner.put(at: spot, in: state)
    }

    private func showTrip(animated: Bool = true) {
        let region = Self.region(around: planner.route.map(\.coordinate) + (planner.trip?.maybe.map(\.coordinate) ?? []))
        withAnimation(animated ? .default : nil) { camera = .region(region) }
    }

    private func showSelection() {
        if let stop = planner.selected { reveal(stop.coordinate) }
    }

    /// Moves the map only if the spot can't be seen.
    private func reveal(_ spot: CLLocationCoordinate2D) {
        if let visible, abs(spot.latitude - visible.center.latitude) < visible.span.latitudeDelta * 0.46,
           abs(spot.longitude - visible.center.longitude) < visible.span.longitudeDelta * 0.46 { return }
        show(spot, meters: 160_000)
    }

    private func show(_ spot: CLLocationCoordinate2D, meters: CLLocationDistance) {
        withAnimation { camera = .region(MKCoordinateRegion(center: spot, latitudinalMeters: meters, longitudinalMeters: meters)) }
    }

    /// The smallest area with every spot in it and some room around them.
    static func region(around spots: [CLLocationCoordinate2D]) -> MKCoordinateRegion {
        guard let first = spots.first else { return PlaceFinder.country }
        var (south, north, west, east) = (first.latitude, first.latitude, first.longitude, first.longitude)
        for spot in spots {
            (south, north) = (min(south, spot.latitude), max(north, spot.latitude))
            (west, east) = (min(west, spot.longitude), max(east, spot.longitude))
        }
        return MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: (south + north) / 2, longitude: (west + east) / 2),
                                  span: MKCoordinateSpan(latitudeDelta: min(max((north - south) * 1.35, 1.5), 120), longitudeDelta: min(max((east - west) * 1.25, 1.5), 300)))
    }
}

/// The white edge that lifts a stop off the map.
private struct Disc: ViewModifier {
    let isPicked: Bool

    func body(content: Content) -> some View {
        content
            .padding(3)
            .background(Color(nsColor: .windowBackgroundColor), in: .circle)
            .overlay { Circle().stroke(isPicked ? Color.accentColor : .clear, lineWidth: 3) }
            .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
            .contentShape(.circle)
    }
}

extension StartPoint {
    func icon(home: StartPoint?) -> String { self == home ? "house.fill" : "flag.fill" }
}

extension StateMapStyle {
    /// Quieter than on the state maps, so the route stands out, but still showing places to stay.
    var tripStyle: MapStyle {
        let places = PointOfInterestCategories.including([.campground, .rvPark, .nationalPark, .park])
        return switch self {
        case .standard: .standard(emphasis: .muted, pointsOfInterest: places)
        case .satellite: .hybrid(pointsOfInterest: places)
        }
    }
}
