import MapKit
import SwiftUI

/// One state up close: a real map with pins, plus a panel for marking the state and its places.
struct StateView: View {
    let state: USState
    /// A place picked from search, ready to add.
    let found: FoundPlace?
    /// While something is typed in the search box, Escape clears it instead of leaving.
    let isSearching: Bool
    let close: () -> Void

    @Environment(TravelStore.self) private var store
    @Environment(PinDraft.self) private var pin
    @Environment(MainWindow.self) private var window
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(PreferenceKey.mapStyle) private var mapStyle = StateMapStyle.standard
    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard
    @State private var camera: MapCameraPosition
    @State private var notice: Notice?
    @State private var asking: Question?
    /// Whether the next click on the map moves the open pin.
    @State private var isMoving = false
    /// How far the open pin has been dragged so far.
    @State private var drag = CGSize.zero
    /// While the mouse is on the open pin, dragging moves the pin and not the map.
    @State private var isOverPin = false

    /// What to do once the open pin is out of the way.
    private enum Next {
        case close, cancel
        case edit(Place, recenter: Bool)
        case add(FoundPlace)
    }

    private struct Question {
        let title: String
        let detail: String
        let canSave: Bool
        let next: Next
    }

    /// Something to say over the map.
    private struct Notice {
        let text: String
        /// The change it can undo. It goes away once that is no longer the latest one.
        var undoes: UndoHistory.Step.ID?
    }

    init(state: USState, found: FoundPlace? = nil, isSearching: Bool = false, close: @escaping () -> Void) {
        self.state = state
        self.found = found
        self.isSearching = isSearching
        self.close = close
        _camera = State(initialValue: .region(state.region))
    }

    /// Never the state's own color: a tint would hide the map and blur where the state ends.
    /// A plain black or white, because maps draw adaptive colors for the Mac's theme and not the app's.
    private var outline: Color { mapStyle == .satellite || colorScheme == .dark ? .white : .black }

    var body: some View {
        HStack(spacing: 0) {
            // Maps run on under the toolbar and sidebar unless clipped, which muddies the text there.
            map.clipped()
                .overlay(alignment: .top) { banner }
            Divider()
            panel
                .frame(width: 300 + textSize.extraWidth)
        }
        .text(.body)
        .background(Color(nsColor: .windowBackgroundColor))
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button("US map", systemImage: "chevron.left") { leave(for: .close) }
                    .keyboardShortcut(pin.place == nil && !isSearching ? .cancelAction : nil)
                    .help("Back to the US map")
            }
        }
        .onChange(of: window.backRequests) { leave(for: .close) }
        .onAppear { if let found { chooseResult(found) } }
        .onChange(of: found?.id) { if let found { chooseResult(found) } }
        .onChange(of: store.data) { pin.mapChanged() }
        .onChange(of: pin.place?.id) { (isMoving, isOverPin, drag) = (false, false, .zero) }
        .onDisappear { pin.discard() }
        .alert(asking?.title ?? "", isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), presenting: asking) { question in
            if question.canSave {
                Button("Save") {
                    saveDraft()
                    go(question.next)
                }
            }
            Button("Don't Save", role: .destructive) {
                pin.discard()
                go(question.next)
            }
            Button("Keep Editing", role: .cancel) {}
        } message: { question in
            Text(question.detail)
        }
    }

    // MARK: Map

    private var map: some View {
        MapReader { proxy in
            Map(position: $camera, interactionModes: isOverPin ? [] : .all) {
                ForEach(Array(state.polygons.enumerated()), id: \.offset) { _, rings in
                    MapPolygon(coordinates: rings[0])
                        .foregroundStyle(.clear)
                        .stroke(outline, lineWidth: 2)
                }
                ForEach(store.data.places.filter { $0.id != pin.place?.id }) { place in
                    Annotation(place.name, coordinate: place.coordinate, anchor: .bottom) {
                        // A button, because a tap gesture on something in a map can miss its clicks.
                        Button { edit(place) } label: { PinView(type: store.data.type(place.typeID), selected: false) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(title(of: place))
                    }
                }
                if let place = pin.place {
                    Annotation(place.name, coordinate: place.coordinate, anchor: .bottom) { openPin(place, proxy) }
                }
            }
            .mapStyle(mapStyle.mapStyle)
            .mapControls {
                MapScaleView()
                MapZoomStepper()
            }
            // Window coordinates, because the toolbar shifts the map's own.
            .onTapGesture(coordinateSpace: .global) { point in
                if let coordinate = proxy.convert(point, from: .global) { clicked(coordinate) }
            }
        }
    }

    /// The pin being added or edited, which can be dragged.
    private func openPin(_ place: Place, _ proxy: MapProxy) -> some View {
        PinView(type: store.data.type(place.typeID), selected: true)
            .offset(drag)
            .onHover { if drag == .zero { isOverPin = $0 } }
            .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .global)
                .onChanged { drag = $0.translation }
                .onEnded { move in
                    // The pin's tip moves as far as the mouse did.
                    if let tip = proxy.convert(place.coordinate, to: .global),
                       let coordinate = proxy.convert(CGPoint(x: tip.x + move.translation.width, y: tip.y + move.translation.height), from: .global) {
                        drop(at: coordinate)
                    }
                    (drag, isOverPin) = (.zero, false)
                })
            .help("Drag to move this pin")
            .accessibilityLabel(title(of: place))
    }

    @ViewBuilder private var banner: some View {
        if isMoving {
            bannerBox {
                Text("Click where the pin should go.")
                Button(sized: "Cancel") { isMoving = false }.keyboardShortcut(.cancelAction)
            }
        } else if let notice, notice.undoes == nil || notice.undoes == store.history.undos.last?.id {
            bannerBox {
                Text(notice.text).fixedSize(horizontal: false, vertical: true)
                if notice.undoes != nil { Button(sized: "Undo") { store.history.undo() } }
                Button("Close", systemImage: "xmark") { self.notice = nil }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
            }
        }
    }

    private func bannerBox(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 12, content: content)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(.regularMaterial, in: .rect(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).stroke(.separator) }
            .shadow(color: .black.opacity(0.2), radius: 8, y: 3)
            .padding(12)
    }

    // MARK: Panel

    @ViewBuilder private var panel: some View {
        if let place = pin.place {
            PlaceEditor(place: Binding(get: { pin.place ?? place }, set: { if pin.place?.id == $0.id { pin.place = $0 } }),
                        isMoving: $isMoving, viewing: state, save: saveDraft, cancel: { leave(for: .cancel) }, delete: deletePin)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    marks
                    places
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var marks: some View {
        let pinned = store.data.pinnedTypes(in: state.code)
        return VStack(alignment: .leading, spacing: 9) {
            Text("What have you done in \(state.name)?")
                .text(.heading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 1)
            ForEach(store.data.types) { type in
                let fromPin = pinned.contains(type.id)
                let mark = store.mark(type.id, in: state.code)
                HStack(spacing: 8) {
                    Toggle(type.name, isOn: mark).labelsHidden().disabled(fromPin)
                        .accessibilityHint(fromPin ? "Checked because of a pin" : "")
                    HStack(spacing: 8) {
                        TypeBadge(type: type, size: 18 * textSize.scale)
                        Text(type.name).lineLimit(2)
                        Spacer(minLength: 8)
                        if fromPin { Text("from a pin").note().fixedSize() }
                    }
                    .contentShape(.rect)
                    .onTapGesture { if !fromPin { mark.wrappedValue.toggle() } }
                    .accessibilityHidden(true)
                }
            }
            if !pinned.isEmpty {
                Text("The ones marked “from a pin” stay checked while you have a place of that kind below.")
                    .note()
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var places: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Places you've been").text(.heading)
            Text("To add one, click its spot on the map, or search for it at the top.")
                .note()
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 4)
            ForEach(store.data.places(in: state.code)) { place in
                Button { edit(place, recenter: true) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        TypeBadge(type: store.data.type(place.typeID), size: 18 * textSize.scale)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(title(of: place)).lineLimit(2)
                            if let dates = place.dateText { Text(dates).note() }
                        }
                        if let photo = place.photos.first {
                            Spacer(minLength: 8)
                            PhotoThumbnail(url: store.photos.url(for: photo), size: 34)
                                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4.5 }
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                }
                .buttonStyle(RowButtonStyle())
                // The highlight reaches past the text, so the text itself stays lined up.
                .padding(.horizontal, -8)
            }
        }
    }

    private func title(of place: Place) -> String {
        place.name.isEmpty ? store.data.type(place.typeID)?.name ?? "Place" : place.name
    }

    // MARK: Actions

    /// A click starts a new place or puts a new pin somewhere else. A saved pin only moves when asked to; otherwise a click closes it.
    private func clicked(_ coordinate: CLLocationCoordinate2D) {
        if pin.place == nil || pin.isNew || isMoving { drop(at: coordinate) } else { leave(for: .cancel) }
    }

    private func drop(at coordinate: CLLocationCoordinate2D) {
        isMoving = false
        guard let home = StateAtlas.shared.state(at: coordinate, viewing: state) else {
            notice = Notice(text: "That spot isn't in a US state, so the pin \(pin.place == nil ? "wasn't added" : "didn't move").")
            return
        }
        put(at: coordinate, in: home)
    }

    private func put(at coordinate: CLLocationCoordinate2D, in home: USState, name: String? = nil) {
        notice = nil
        if pin.place == nil {
            pin.add(Place(stateCode: home.code, typeID: onlyType ?? Place.noType, name: name ?? "", latitude: coordinate.latitude, longitude: coordinate.longitude))
        } else {
            pin.move(latitude: coordinate.latitude, longitude: coordinate.longitude, state: home.code, name: name)
        }
    }

    /// A new place starts with no type, so a wrong one can't slip through. With only one there is nothing to choose.
    private var onlyType: UUID? { store.data.types.count == 1 ? store.data.types[0].id : nil }

    /// A search result is somewhere new, so it never moves a pin that is already on the map.
    private func chooseResult(_ result: FoundPlace) {
        if pin.isNew, pin.place != nil { go(.add(result)) } else { leave(for: .add(result)) }
    }

    private func edit(_ place: Place, recenter: Bool = false) {
        guard place.id != pin.place?.id else { return }
        leave(for: .edit(place, recenter: recenter))
    }

    /// Closes the open pin, asking first if it has unsaved changes, and then goes on.
    private func leave(for next: Next) {
        if pin.hasChanges {
            asking = Question(title: pin.question, detail: pin.questionDetail, canSave: !pin.isMissingType, next: next)
        } else {
            pin.discard()
            go(next)
        }
    }

    private func go(_ next: Next) {
        switch next {
        case .close: close()
        case .cancel: break
        case .edit(let place, let recenter):
            notice = nil
            pin.edit(place)
            if recenter { show(place.coordinate, meters: 40_000) }
        case .add(let result):
            put(at: result.coordinate, in: result.state, name: result.name)
            show(result.coordinate, meters: 20_000)
        }
    }

    private func show(_ spot: CLLocationCoordinate2D, meters: CLLocationDistance) {
        withAnimation { camera = .region(MKCoordinateRegion(center: spot, latitudinalMeters: meters, longitudinalMeters: meters)) }
    }

    private func saveDraft() {
        if let saved = pin.save(), saved.stateCode != state.code, let other = StateAtlas.shared[saved.stateCode] {
            notice = Notice(text: "Saved in \(other.name).")
        }
    }

    private func deletePin() {
        guard let place = pin.place else { return }
        pin.delete()
        notice = Notice(text: "Deleted “\(title(of: place))”.", undoes: store.history.undos.last?.id)
    }
}

/// A pin in its type's color, with the type's icon in the head.
private struct PinView: View {
    let type: StayType?
    let selected: Bool

    var body: some View {
        let width: CGFloat = selected ? 38 : 28
        PinShape()
            .fill(type.map { Color(hex: $0.colorHex) } ?? .gray)
            .stroke(.white, lineWidth: 2)
            .overlay(alignment: .top) {
                Group {
                    if type == nil {
                        // A new pin that has yet to be given a type.
                        Image(systemName: "questionmark").font(.system(size: width * 0.5, weight: .bold)).foregroundStyle(.white)
                    } else {
                        TypeIcon(type: type, size: width * 0.58)
                    }
                }
                .frame(width: width, height: width)
            }
            .frame(width: width, height: width * 1.32)
            .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
            .contentShape(.rect)
    }
}

/// A round head narrowing to a point at the bottom center, which marks the exact spot.
private struct PinShape: Shape {
    func path(in rect: CGRect) -> Path {
        let r = rect.width / 2
        let center = CGPoint(x: rect.midX, y: rect.minY + r)
        return Path { p in
            p.addArc(center: center, radius: r, startAngle: .degrees(155), endAngle: .degrees(25), clockwise: false)
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            p.closeSubpath()
        }
    }
}

extension Place {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }

    var dateText: String? {
        switch (arrival, departure) {
        case let (a?, d?) where d > a: (a.date ..< d.date).formatted(date: .abbreviated, time: .omitted)
        case let (a?, _): a.date.formatted(date: .abbreviated, time: .omitted)
        default: nil
        }
    }
}
