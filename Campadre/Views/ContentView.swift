import MapKit
import SwiftUI

struct ContentView: View {
    @Environment(TravelStore.self) private var store
    @Environment(PinDraft.self) private var pin
    @Environment(TripPlanner.self) private var planner
    @Environment(MainWindow.self) private var window
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @AppStorage(PreferenceKey.mode) private var mode = AppMode.visited
    /// The state the US map is zoomed toward.
    @State private var zoomTarget: USState?
    /// The state whose detailed map is showing.
    @State private var openState: USState?
    /// The place last picked from search, for its state to show.
    @State private var found: FoundPlace?
    /// A pin to open along with its state.
    @State private var opening: Place?
    /// Whether to ask about the open pin before going to the trips.
    @State private var isLeavingPin = false
    /// What to do once there.
    @State private var afterSwitch: (() -> Void)?
    @State private var search = PlaceSearch()
    @State private var detail = ViewLocator()
    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard

    /// The state searches are limited to. Trips cross state lines.
    private var searchState: USState? { mode == .visited ? openState : nil }

    /// While planning, whatever part of the map is showing is searched first.
    private var searchArea: MKCoordinateRegion? { mode == .trips ? planner.visible : nil }

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                Picker("Show", selection: Binding(get: { mode }, set: show)) {
                    Text("Visited").tag(AppMode.visited)
                    Text("Trips").tag(AppMode.trips)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .text(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                ArrivalCard()
                if mode == .visited { RankingList().text(.body) } else { TripList().text(.body) }
            }
            // macOS works out the least height for a sidebar with its words wrapped far too narrow, which pushed the ends out of a small window.
            .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
            .navigationSplitViewColumnWidth(min: 310 + textSize.extraWidth, ideal: 320 + textSize.extraWidth, max: 380 + textSize.extraWidth)
        } detail: {
            // One flat top bar with one line under it. The system's own shading differs over maps, plain areas and scrolling lists.
            VStack(spacing: 0) {
                Divider()
                ZStack(alignment: .top) {
                    // It stays underneath the trips, so it can have the keyboard again as soon as they close.
                    USMapView(zoomTarget: zoomTarget, isShowing: mode == .visited, open: { open($0) })
                        .text(.body)
                        .accessibilityHidden(openState != nil || mode == .trips)
                    if mode == .trips {
                        TripView(isSearching: !search.query.isEmpty, open: open)
                    } else {
                        if let openState {
                            StateView(state: openState, found: found, opening: opening, isSearching: !search.query.isEmpty, close: close)
                                .id(openState.code)
                                .transition(.opacity)
                        } else if let notice = planner.currentNotice {
                            // The state and trip maps show it themselves.
                            TripNotice(notice: notice).text(.body)
                        }
                    }
                    if search.isShowingResults {
                        SearchResults(search: search, state: searchState, stateDetail: mode == .trips ? "Show this state" : "Open this state", picked: go)
                            .text(.body)
                            .offset(x: (search.box.midX ?? 0) - (detail.midX ?? search.box.midX ?? 0), y: 6)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(detail.marker)
            .background(Color(nsColor: .windowBackgroundColor))
            .navigationTitle(title)
            .navigationSubtitle(subtitle)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    SearchField(search: search, state: searchState, prompt: mode == .trips && planner.trip != nil ? "Search for a stop to add" : "Search the US", picked: go)
                }
            }
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            .task(id: [search.query, searchState?.code ?? "", planner.between?.to.id.uuidString ?? ""]) { await search.run(in: searchState, near: searchArea) }
        }
        .tripSheets(for: planner)
        .onChange(of: isShowingState, initial: true) { window.isShowingState = isShowingState }
        .onChange(of: window.findRequests) { search.focus() }
        .onChange(of: window.wanted) {
            if let wanted = window.wanted { show(wanted, then: window.next) }
            (window.wanted, window.next) = (nil, nil)
        }
        .onAppear {
            // Otherwise macOS reopens the Colors window at launch if it was open at quit.
            NSColorPanel.shared.isRestorable = false
            NSColorPanel.shared.close()
        }
        // For closing the window. The state view asks about moving around in the app, and the app itself about quitting.
        .dismissalConfirmationDialog(unsaved.question, shouldPresent: !unsaved.isEmpty) {
            ForEach(unsaved.choices) { choice in
                Button(choice.title, role: choice.loses ? .destructive : nil, action: choice.action)
            }
        } message: {
            Text(unsaved.detail)
        }
        .alert("Travel history", isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })) {
            Button("OK") { store.problem = nil }
        } message: {
            Text(store.problem ?? "")
        }
        .alert(pin.question, isPresented: $isLeavingPin) {
            if !pin.isMissingType {
                Button("Save") {
                    pin.save()
                    switchTo(.trips)
                    goOn()
                }
            }
            Button("Don't Save", role: .destructive) {
                pin.discard()
                switchTo(.trips)
                goOn()
            }
            Button("Keep Editing", role: .cancel) { afterSwitch = nil }
        } message: {
            Text(pin.questionDetail)
        }
    }

    private var unsaved: UnsavedWork { UnsavedWork(pin: pin, planner: planner) }

    private var isShowingState: Bool { mode == .visited && openState != nil }

    private var title: String {
        mode == .trips ? planner.trip?.name ?? "Trips" : openState?.name ?? "Campadre"
    }

    private var subtitle: String {
        if mode == .trips { return tripSubtitle }
        if let openState { return store.data.topType(in: openState.code)?.name ?? "Not visited" }
        let visited = store.data.markedStates.subtracting(["DC"]).count
        return visited == 0 ? "No states yet" : "\(visited) state\(visited == 1 ? "" : "s") visited"
    }

    /// "5 stops, 1,440 miles", without the miles until every drive is known.
    private var tripSubtitle: String {
        guard let stops = planner.plan?.days.map(\.stop) else { return "No trips yet" }
        let count = stops.isEmpty ? "No stops yet" : "\(stops.count) stop\(stops.count == 1 ? "" : "s")"
        let route = planner.route
        let drives = zip(route, route.dropFirst()).map { planner.drives.drive(from: $0, to: $1) }
        guard !drives.isEmpty, !drives.contains(nil) else { return count }
        return "\(count), \(Int(drives.compactMap { $0?.meters }.reduce(0, +) / 1609.344).formatted()) miles"
    }

    // MARK: Going places

    /// Switches between places visited and trips, asking first about a pin with unsaved changes.
    private func show(_ side: AppMode) { show(side, then: nil) }

    private func show(_ side: AppMode, then next: (() -> Void)?) {
        afterSwitch = next
        if side != mode {
            guard !pin.hasChanges else {
                isLeavingPin = true
                return
            }
            switchTo(side)
        }
        goOn()
    }

    /// Does what was waiting for the switch. The new side has to be there first, and the question gone.
    private func goOn() {
        guard let next = afterSwitch else { return }
        afterSwitch = nil
        Task { next() }
    }

    private func switchTo(_ side: AppMode) {
        search.clear()
        (found, opening) = (nil, nil)
        mode = side
    }

    /// Goes to whatever was picked from search.
    private func go(to pick: PlaceSearch.Pick) {
        switch pick {
        case .state(let state) where mode == .trips: planner.look = state.region
        // With no trip to add it to, only show where it is.
        case .place(let place) where mode == .trips && planner.trip == nil:
            planner.look = MKCoordinateRegion(center: place.coordinate, latitudinalMeters: 160_000, longitudinalMeters: 160_000)
        case .place(let place) where mode == .trips: planner.put(at: place.coordinate, in: place.state, name: place.name)
        case .state(let state): open(state)
        case .place(let place) where openState != nil: found = place
        case .place(let place): open(place.state, at: place)
        }
    }

    /// Goes from a trip to a pin on its state's map.
    private func open(_ place: Place) {
        guard let state = StateAtlas.shared[place.stateCode] else { return }
        switchTo(.visited)
        (opening, zoomTarget, openState) = (place, state, state)
    }

    private func open(_ state: USState, at place: FoundPlace? = nil) {
        guard zoomTarget == nil else { return }
        search.clear()
        planner.notice = nil
        (found, opening) = (place, nil)
        guard !reduceMotion else {
            zoomTarget = state
            openState = state
            return
        }
        withAnimation(.easeInOut(duration: 0.5)) {
            zoomTarget = state
        } completion: {
            withAnimation(.easeOut(duration: 0.25)) { openState = state }
        }
    }

    private func close() {
        search.clear()
        planner.notice = nil
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { openState = nil }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.5)) { zoomTarget = nil }
    }
}
