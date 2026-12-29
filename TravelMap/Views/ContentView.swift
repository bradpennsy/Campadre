import SwiftUI

struct ContentView: View {
    @Environment(TravelStore.self) private var store
    @Environment(PinDraft.self) private var pin
    @Environment(MainWindow.self) private var window
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The state the US map is zoomed toward.
    @State private var zoomTarget: USState?
    /// The state whose detailed map is showing.
    @State private var openState: USState?
    /// The place last picked from search, for its state to show.
    @State private var found: FoundPlace?
    @State private var search = PlaceSearch()
    @State private var detail = ViewLocator()
    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard

    var body: some View {
        NavigationSplitView {
            RankingList()
                .text(.body)
                .navigationSplitViewColumnWidth(min: 300 + textSize.extraWidth, ideal: 310 + textSize.extraWidth, max: 380 + textSize.extraWidth)
        } detail: {
            // One flat top bar with one line under it. The system's own shading differs over maps, plain areas and scrolling lists.
            VStack(spacing: 0) {
                Divider()
                ZStack(alignment: .top) {
                    USMapView(zoomTarget: zoomTarget, open: { open($0) })
                        .text(.body)
                        .accessibilityHidden(openState != nil)
                    if let openState {
                        StateView(state: openState, found: found, isSearching: !search.query.isEmpty, close: close)
                            .id(openState.code)
                            .transition(.opacity)
                    }
                    if search.isShowingResults {
                        SearchResults(search: search, state: openState, picked: go)
                            .text(.body)
                            .offset(x: (search.box.midX ?? 0) - (detail.midX ?? search.box.midX ?? 0), y: 6)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(detail.marker)
            .background(Color(nsColor: .windowBackgroundColor))
            .navigationTitle(openState?.name ?? "Travel Map")
            .navigationSubtitle(subtitle)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    SearchField(search: search, state: openState, picked: go)
                }
            }
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            .task(id: [search.query, openState?.code ?? ""]) { await search.run(in: openState) }
        }
        .onChange(of: openState?.code) { window.isShowingState = openState != nil }
        .onChange(of: window.findRequests) { search.focus() }
        .onAppear {
            // Otherwise macOS reopens the Colors window at launch if it was open at quit.
            NSColorPanel.shared.isRestorable = false
            NSColorPanel.shared.close()
        }
        // For closing the window and quitting. The state view asks about moving around in the app.
        .dismissalConfirmationDialog(pin.question, shouldPresent: pin.hasChanges) {
            if !pin.isMissingType { Button("Save") { pin.save() } }
            Button("Don't Save", role: .destructive) { pin.discard() }
        } message: {
            Text(pin.questionDetail)
        }
        .alert("Travel history", isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })) {
            Button("OK") { store.problem = nil }
        } message: {
            Text(store.problem ?? "")
        }
    }

    private var subtitle: String {
        if let openState { return store.data.topType(in: openState.code)?.name ?? "Not visited" }
        let visited = store.data.markedStates.subtracting(["DC"]).count
        return visited == 0 ? "No states yet" : "\(visited) state\(visited == 1 ? "" : "s") visited"
    }

    /// Goes to whatever was picked from search.
    private func go(to pick: PlaceSearch.Pick) {
        switch pick {
        case .state(let state): open(state)
        case .place(let place) where openState != nil: found = place
        case .place(let place): open(place.state, at: place)
        }
    }

    private func open(_ state: USState, at place: FoundPlace? = nil) {
        guard zoomTarget == nil else { return }
        search.clear()
        found = place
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
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { openState = nil }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.5)) { zoomTarget = nil }
    }
}
