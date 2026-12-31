import SwiftUI

/// The whole country, each state filled with the color of its top-ranked visit and marked with its icon.
struct USMapView: View {
    let zoomTarget: USState?
    /// Off while the trips cover it.
    let isShowing: Bool
    let open: (USState) -> Void

    @Environment(TravelStore.self) private var store
    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard
    @State private var hovered: USState?
    /// Where the arrow keys have got to.
    @State private var cursor: USState?
    /// Off when a click, not a key, brought the keyboard here.
    @State private var showsCursor = false
    @FocusState private var hasKeyboard: Bool
    @State private var headerHeight: CGFloat = 44

    private var canUseKeys: Bool { isShowing && zoomTarget == nil }

    private let atlas = StateAtlas.shared
    /// States too small to click comfortably get a label out in the Atlantic, listed north to south.
    private static let sideLabels = ["MA", "RI", "CT", "NJ", "DE", "MD", "DC"]
    private static let topLabels = ["VT", "NH"]
    /// Too narrow for an icon beside the letters, so it goes above them.
    private static let narrow: Set<String> = ["ID", "IL", "IN", "MS", "AL", "FL", "LA", "WI", "MI", "ME", "CA", "NV", "UT", "MN", "AR", "WV", "AK", "GA"]

    /// The state map letters grow less than other text, because the states don't grow at all.
    private var letters: CGFloat { 11 * (1 + (textSize.scale - 1) / 2) }
    private var chipSize: CGSize { CGSize(width: letters * 4.2, height: letters * 1.8) }

    /// The state to point out: the one under the mouse, or the one the arrow keys are on.
    private var highlighted: USState? { hovered ?? (hasKeyboard && showsCursor ? cursor : nil) }

    var body: some View {
        GeometryReader { geo in
            let layout = MapLayout(size: geo.size, mapHeight: atlas.mapHeight, top: headerHeight + 30, right: chipSize.width + 24)
            ZStack(alignment: .topLeading) {
                ForEach(atlas.states) { state in
                    let shape = StateShape(path: state.mapPath, layout: layout)
                    shape
                        .fill(fill(for: state))
                        .overlay { shape.stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 1) }
                        .overlay {
                            if highlighted?.code == state.code { shape.stroke(.primary, style: StrokeStyle(lineWidth: 2, lineJoin: .round)) }
                        }
                        .contentShape(StateShape(path: state.clickArea, layout: layout))
                        .onTapGesture { open(state) }
                        .contextMenu { StateMenu(state: state, open: open) }
                        .zIndex(highlighted?.code == state.code ? 1 : 0)
                        .accessibilityElement()
                        .accessibilityLabel(describe(state))
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { open(state) }
                        .accessibilityActions { StateMenu(state: state, open: open) }
                }
                labels(layout).opacity(zoomTarget == nil ? 1 : 0).zIndex(2)
            }
            // One hover area for the whole map: `onHover` on each state would use its full frame, not its outline.
            .contentShape(.rect)
            .onContinuousHover { phase in
                switch phase {
                case .active(let point): hovered = state(at: point, layout)
                case .ended: hovered = nil
                }
            }
            .scaleEffect(zoom(layout).scale, anchor: .topLeading)
            .offset(zoom(layout).offset)
            .allowsHitTesting(zoomTarget == nil)
        }
        .clipped()
        .overlay(alignment: .top) {
            header
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
                .padding(.top, 16)
                .opacity(zoomTarget == nil ? 1 : 0)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .focusable(canUseKeys)
        .focused($hasKeyboard)
        .focusEffectDisabled()
        .onChange(of: hasKeyboard) {
            // Tab shows where the keys have got to. A click doesn't, nor does a shortcut that led back here.
            if hasKeyboard { showsCursor = NSApp.currentEvent.map { $0.type == .keyDown && !$0.modifierFlags.contains(.command) } ?? false }
        }
        .onMoveCommand(perform: move)
        .onKeyPress(keys: [.return, .space]) { _ in
            guard showsCursor, let cursor else { return .ignored }
            open(cursor)
            return .handled
        }
        .onAppear {
            cursor = cursor ?? atlas["KS"]
            hasKeyboard = canUseKeys
        }
        // Back from a state or the trips, the arrow keys work again without a click on the map first.
        .onChange(of: canUseKeys) { if canUseKeys { hasKeyboard = true } }
    }

    private func move(_ direction: MoveCommandDirection) {
        // The first press only shows where the keys start from.
        if showsCursor, let cursor, let next = atlas.neighbor(of: cursor, toward: direction) { self.cursor = next }
        showsCursor = true
        hovered = nil
    }

    // MARK: Above the map

    /// How to begin while the map is empty, and after that a reminder that stays put while the line under it names each state.
    private var header: some View {
        VStack(spacing: 8) {
            if store.data.markedStates.isEmpty {
                GettingStarted()
            } else {
                Text("Click a state to open it. To mark it quickly, right-click it, or click it with two fingers.")
                    .note()
                    .multilineTextAlignment(.center)
            }
            details
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(!store.data.markedStates.isEmpty)
    }

    /// Everything done in the state being pointed at, not only what colors it.
    private var details: some View {
        HStack(spacing: 10) {
            if let highlighted {
                let marks = store.data.marks(in: highlighted.code)
                Text(highlighted.name).text(.heading)
                if marks.isEmpty { Text("Not visited").foregroundStyle(Color.note) }
                ForEach(store.data.types.filter { marks.contains($0.id) }) { type in
                    HStack(spacing: 4) {
                        TypeBadge(type: type, size: 16 * textSize.scale)
                        Text(type.name)
                    }
                }
            } else {
                // Keeps the space, so the map doesn't jump.
                Text(" ")
            }
        }
        .text(.body)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(height: 18 * textSize.scale)
        .accessibilityHidden(true)
    }

    // MARK: Labels

    private func labels(_ layout: MapLayout) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(atlas.states.filter { !Self.sideLabels.contains($0.code) && !Self.topLabels.contains($0.code) }) { state in
                label(for: state, stacked: Self.narrow.contains(state.code))
                    .foregroundStyle(state.code == "HI" ? .primary : ink(for: state))
                    .position(labelPosition(state, layout))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            ForEach(Self.topLabels + Self.sideLabels, id: \.self) { code in
                if let state = atlas[code] {
                    let spot = chipCenter(code, layout)
                    Path { p in
                        p.move(to: layout.point(state.labelPoint))
                        p.addLine(to: Self.topLabels.contains(code)
                            ? CGPoint(x: spot.x, y: spot.y + chipSize.height / 2) : CGPoint(x: spot.x - chipSize.width / 2, y: spot.y))
                    }
                    .stroke(.secondary, lineWidth: 1)
                    .allowsHitTesting(false)
                    chip(state).position(spot)
                }
            }
        }
    }

    /// A state's letters, with its icon once it has one, so the map can be read without telling the colors apart.
    private func label(for state: USState, stacked: Bool) -> some View {
        let type = store.data.topType(in: state.code)
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 1)) : AnyLayout(HStackLayout(spacing: 3))
        return layout {
            if let type {
                Image(systemName: type.icon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: letters * 1.2, height: letters * 1.2)
            }
            Text(state.code).font(.system(size: letters, weight: .semibold)).fixedSize()
        }
    }

    private func labelPosition(_ state: USState, _ layout: MapLayout) -> CGPoint {
        if state.code == "HI" { return layout.hawaiiLabel(state) }
        // Bent states have their center of area near an edge or a neighbor's label.
        let nudge: CGSize = switch state.code {
        case "FL": CGSize(width: 0.016, height: 0)
        case "LA": CGSize(width: -0.008, height: 0)
        case "WV": CGSize(width: -0.006, height: 0.003)
        case "VA": CGSize(width: 0.009, height: 0.004)
        default: .zero
        }
        return layout.point(CGPoint(x: state.labelPoint.x + nudge.width, y: state.labelPoint.y + nudge.height))
    }

    private func chip(_ state: USState) -> some View {
        label(for: state, stacked: false)
            .foregroundStyle(ink(for: state))
            .frame(width: chipSize.width, height: chipSize.height)
            .background(fill(for: state), in: .rect(cornerRadius: 5))
            .overlay {
                if highlighted?.code == state.code { RoundedRectangle(cornerRadius: 5).stroke(.primary, lineWidth: 2) }
            }
            .contentShape(.rect)
            .onTapGesture { open(state) }
            .contextMenu { StateMenu(state: state, open: open) }
            .accessibilityHidden(true)
    }

    private func chipCenter(_ code: String, _ layout: MapLayout) -> CGPoint {
        if let i = Self.topLabels.firstIndex(of: code), let vermont = atlas["VT"] {
            let box = vermont.mapPath.boundingRect
            let top = layout.point(CGPoint(x: box.minX, y: box.minY))
            // Side by side, ending where Maine begins.
            return CGPoint(x: top.x + 29 - chipSize.width / 2 - CGFloat(1 - i) * (chipSize.width + 6), y: top.y - 26)
        }
        let i = Self.sideLabels.firstIndex(of: code) ?? 0
        let first = layout.point(atlas["MA"]?.labelPoint ?? .zero).y + 18
        return CGPoint(x: layout.mapRight + 9 + chipSize.width / 2, y: first + CGFloat(i) * (chipSize.height + 5))
    }

    /// What the mouse is over: a small state's label, or a state on the map.
    private func state(at point: CGPoint, _ layout: MapLayout) -> USState? {
        for code in Self.topLabels + Self.sideLabels {
            let center = chipCenter(code, layout)
            if abs(point.x - center.x) <= chipSize.width / 2, abs(point.y - center.y) <= chipSize.height / 2 {
                return atlas[code]
            }
        }
        return atlas.state(atMapPoint: layout.mapPoint(point))
    }

    private func fill(for state: USState) -> Color {
        store.data.topType(in: state.code).map { Color(hex: $0.colorHex) } ?? .unvisited
    }

    private func ink(for state: USState) -> Color {
        store.data.topType(in: state.code).map { .ink(on: $0.colorHex) } ?? .primary.opacity(0.7)
    }

    /// For VoiceOver: the state and everything done there.
    private func describe(_ state: USState) -> String {
        let marks = store.data.marks(in: state.code)
        let names = store.data.types.filter { marks.contains($0.id) }.map(\.name)
        return "\(state.name): \(names.isEmpty ? "Not visited" : names.joined(separator: ", "))"
    }

    private func zoom(_ layout: MapLayout) -> (scale: CGFloat, offset: CGSize) {
        guard let zoomTarget else { return (1, .zero) }
        let box = zoomTarget.mapPath.boundingRect
        let origin = layout.point(box.origin)
        let size = CGSize(width: box.width * layout.scale, height: box.height * layout.scale)
        let scale = min(layout.size.width * 0.85 / size.width, layout.size.height * 0.85 / size.height, 40)
        return (scale, CGSize(width: layout.size.width / 2 - (origin.x + size.width / 2) * scale,
                              height: layout.size.height / 2 - (origin.y + size.height / 2) * scale))
    }
}

/// The three steps to a first colored state. Shown until there is one.
private struct GettingStarted: View {
    private static let steps = ["Click a state you've been to", "Check what you did there", "Go back to see it in color"]

    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard

    var body: some View {
        VStack(spacing: 10) {
            Text("Where have you been?").text(.title)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 22) { steps }
                VStack(alignment: .leading, spacing: 6) { steps }
            }
        }
    }

    private var steps: some View {
        ForEach(Array(Self.steps.enumerated()), id: \.offset) { i, step in
            HStack(spacing: 7) {
                Text("\(i + 1)")
                    .text(.heading)
                    .foregroundStyle(.white)
                    .frame(width: 20 * textSize.scale, height: 20 * textSize.scale)
                    .background(Color.accentColor, in: .circle)
                Text(step).text(.body).fixedSize()
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// Fits the 1-wide US map into the window, leaving room for the text above it and the labels beside it.
private struct MapLayout {
    let size: CGSize
    let scale: CGFloat
    let origin: CGPoint

    init(size: CGSize, mapHeight: CGFloat, top: CGFloat, right: CGFloat) {
        let left: CGFloat = 24, bottom: CGFloat = 24
        self.size = size
        scale = max(1, min(size.width - left - right, (size.height - top - bottom) / mapHeight))
        origin = CGPoint(x: left + (size.width - left - right - scale) / 2,
                         y: top + (size.height - top - bottom - scale * mapHeight) / 2)
    }

    var mapRight: CGFloat { origin.x + scale }

    func point(_ p: CGPoint) -> CGPoint { CGPoint(x: origin.x + p.x * scale, y: origin.y + p.y * scale) }

    func mapPoint(_ p: CGPoint) -> CGPoint { CGPoint(x: (p.x - origin.x) / scale, y: (p.y - origin.y) / scale) }

    /// Hawaii's islands are too thin to hold a label, so it goes just above and to the right of the chain.
    func hawaiiLabel(_ state: USState) -> CGPoint {
        let box = state.mapPath.boundingRect
        return point(CGPoint(x: box.midX + box.width * 0.2, y: box.minY + box.height * 0.1))
    }
}

private struct StateShape: Shape {
    let path: Path
    let layout: MapLayout

    func path(in rect: CGRect) -> Path {
        path.applying(CGAffineTransform(translationX: layout.origin.x, y: layout.origin.y).scaledBy(x: layout.scale, y: layout.scale))
    }
}
