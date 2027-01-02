// Runs the app's real window, hidden off screen, on made-up travels.
import AppKit
import SwiftUI
import MapKit

typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?

@MainActor final class Kit {
    let out = CommandLine.arguments[1], fixtures = URL(filePath: CommandLine.arguments[2]), part = CommandLine.arguments[3]
    let store: TravelStore, pin: PinDraft, files: MapFiles, window: NSWindow, planner: TripPlanner, drives: DriveTimes
    var failures = 0
    let main = MainWindow()
    let capture = unsafeBitCast(dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage"), to: Capture.self)

    init(find: DriveTimes.Finder? = nil) {
        NSApplication.shared.setActivationPolicy(.prohibited)
        setvbuf(stdout, nil, _IONBF, 0)
        // Hidden windows count as seen and in use, or maps don't draw and clicks are swallowed.
        let seen: @convention(block) (AnyObject) -> UInt = { _ in NSWindow.OcclusionState.visible.rawValue }
        method_setImplementation(class_getInstanceMethod(NSWindow.self, #selector(getter: NSWindow.occlusionState))!, imp_implementationWithBlock(seen))
        let yes: @convention(block) (AnyObject) -> Bool = { _ in true }
        for k in ["isKeyWindow", "isMainWindow"] { method_setImplementation(class_getInstanceMethod(NSWindow.self, NSSelectorFromString(k))!, imp_implementationWithBlock(yes)) }
        method_setImplementation(class_getInstanceMethod(NSApplication.self, NSSelectorFromString("isActive"))!, imp_implementationWithBlock(yes))
        let home = URL(filePath: out).appending(path: "map"), trash = URL(filePath: out).appending(path: "trash")
        try? FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
        store = TravelStore(folder: home, photos: PhotoFiles(folder: home.appending(path: "Photos")) { try? FileManager.default.moveItem(at: $0, to: trash.appending(path: $0.lastPathComponent)) })
        pin = PinDraft(store: store); files = MapFiles(store: store)
        try? FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        if find == nil { try? FileManager.default.copyItem(at: fixtures.appending(path: "drive-times.json"), to: home.appending(path: "drives.json")) }
        drives = find.map { DriveTimes(folder: home, find: $0) } ?? DriveTimes(folder: home)
        planner = TripPlanner(store: store, drives: drives)
        let host = NSHostingView(rootView: ContentView().environment(store).environment(pin).environment(planner).environment(main).frame(minWidth: 960, minHeight: 600).fileWindows(for: files).followsTheme())
        host.sceneBridgingOptions = .all
        window = NSWindow(contentRect: NSRect(x: -6000, y: -6000, width: 1240, height: 780), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.contentView = host
        window.setContentSize(NSSize(width: 1240, height: 780))
        NSApp.finishLaunching()
        // Without this SwiftUI doesn't describe its controls.
        let set = NSSelectorFromString("accessibilitySetValue:forAttribute:")
        if NSApp.responds(to: set) { _ = NSApp.perform(set, with: NSNumber(value: true), with: "AXEnhancedUserInterface") }
    }
    var clicks = 10

    func fill() {
        store.update { d in
            d.types = [("Lived", "E3C700"), ("Camped (full hookups)", "35772A"), ("Dry Camped", "AA7942"), ("Boondocked", "C2410C"), ("Stayed in a hotel", "2F66C8"), ("Driven through", "801D7F")].map { StayType(name: $0.0, colorHex: $0.1) }
            func t(_ i: Int) -> UUID { d.types[i].id }
            d.manualMarks = ["UT": [t(3)], "CO": [t(5)], "MO": [t(5), t(4)], "NM": [t(2)], "TN": [t(0)], "GA": [t(4)], "OH": [t(5)], "NJ": [t(5)], "VT": [t(1)], "HI": [t(4)], "KY": [t(1)]]
            let spots = [(36.58, -93.31, "Table Rock State Park"), (38.95, -92.33, ""), (37.2, -91.3, "Ozark riverways")]
            for (i, p) in spots.enumerated() { d.places.append(Place(stateCode: "MO", typeID: t(i + 1), name: p.2, latitude: p.0, longitude: p.1, arrival: i == 0 ? CalendarDay(year: 2024, month: 7, day: 4) : nil, departure: i == 0 ? CalendarDay(year: 2024, month: 7, day: 6) : nil, notes: i == 0 ? "Quiet at night" : "")) }
        }
        store.history.clear()
    }

    /// A made-up trip under way: three stops made, five ahead and one maybe.
    @discardableResult func fillTrip() -> Trip {
        fill()
        let today = CalendarDay.today
        store.update { d in
            func pin(_ s: String, _ n: String, _ a: Double, _ b: Double, _ t: Int, _ from: Int, _ to: Int) -> Place { Place(stateCode: s, typeID: d.types[t].id, name: n, latitude: a, longitude: b, arrival: today.adding(from), departure: today.adding(to), notes: "") }
            let made = [pin("MO", "Bennett Spring State Park", 37.726, -92.857, 1, -7, -4), pin("AR", "Devil's Den State Park", 35.78, -94.25, 1, -4, -1), pin("TX", "Amarillo", 35.190, -101.83, 3, -1, 1)]
            d.places += made
            func stop(_ s: String, _ n: String, _ a: Double, _ b: Double, _ t: Int?, _ nights: Int, _ booked: Int? = nil) -> Stop { Stop(stateCode: s, name: n, latitude: a, longitude: b, typeID: t.map { d.types[$0].id }, nights: nights, booked: booked.map { today.adding($0) }) }
            var trip = Trip(name: "Desert loop", start: today.adding(-7), end: today.adding(17), stops: made.map { Stop($0) })
            trip.stops += [stop("NM", "Santa Fe", 35.687, -105.938, 4, 2), stop("NM", "Chaco Culture", 36.03, -107.91, 3, 1), stop("AZ", "Mather Campground", 36.05, -112.12, 1, 3, 6), stop("NV", "Las Vegas", 36.17, -115.14, nil, 1), stop("CA", "San Diego", 32.72, -117.16, 1, 2)]
            trip.stops[5].confirmation = "ABC-1234"; trip.stops[5].checkIn = "2 PM"
            trip.maybe = [stop("NM", "White Sands", 32.78, -106.17, 3, 1)]
            d.trips = [trip]
        }
        store.history.clear()
        return store.data.trips[0]
    }

    /// Runs the app's own event queue, which tap and drag gestures need. Time the app is held up doesn't count, or a busy Mac would fail the checks.
    func spin(_ t: Double) {
        for _ in 0..<max(1, Int((t / 0.02).rounded())) {
            let end = Date(timeIntervalSinceNow: 0.02)
            while let e = NSApp.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) { NSApp.sendEvent(e) }
        }
    }
    /// Waits until something is so, up to a limit.
    func wait(_ limit: Double = 5, _ done: () -> Bool) { let end = Date(timeIntervalSinceNow: limit); while !done(), Date.now < end { spin(0.05) } }
    func check(_ ok: Bool, _ what: String, _ detail: @autoclosure () -> String = "") { if ok { print("ok  ", what) } else { failures += 1; print("FAIL", what, "|", detail()) } }
    func finish() -> Never { print(failures == 0 ? "ALL OK" : "\(failures) FAILED"); exit(0) }

    // MARK: Looking

    func all(_ v: NSView) -> [NSView] { [v] + v.subviews.flatMap(all) }
    func views(_ w: NSWindow? = nil) -> [NSView] { all((w ?? window).contentView!.superview!) }
    func shot(_ name: String, _ w: NSWindow? = nil) {
        guard let img = capture(.null, 8, UInt32((w ?? window).windowNumber), 1)?.takeRetainedValue() else { return print("no picture", name) }
        try? NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!.write(to: URL(filePath: "\(out)/\(name).png"))
    }
    func others() -> [NSWindow] { NSApp.windows.filter { $0 !== window && $0.isVisible && $0.contentView != nil && $0.frame.width > 80 } }

    struct Element { let role: String, label: String, value: String, frame: NSRect, enabled: Bool, object: AnyObject }
    /// What VoiceOver would find, with where it is on screen.
    func elements(_ w: NSWindow? = nil) -> [Element] {
        var found: [Element] = [], seen = Set<ObjectIdentifier>()
        func raw(_ e: AnyObject, _ k: String) -> Any? { e.responds(to: NSSelectorFromString(k)) ? (e as? NSObject)?.value(forKey: k) : nil }
        func walk(_ e: AnyObject, _ d: Int) {
            guard d < 70, seen.insert(ObjectIdentifier(e)).inserted else { return }
            let label = [raw(e, "accessibilityLabel"), raw(e, "accessibilityTitle")].compactMap { $0 as? String ?? ($0 as? NSAttributedString)?.string }.first { !$0.isEmpty } ?? ""
            found.append(Element(role: raw(e, "accessibilityRole") as? String ?? "", label: label, value: raw(e, "accessibilityValue").map { "\($0)" } ?? "", frame: (raw(e, "accessibilityFrame") as? NSValue)?.rectValue ?? .zero, enabled: raw(e, "isAccessibilityEnabled") as? Bool ?? true, object: e))
            for c in raw(e, "accessibilityChildren") as? [AnyObject] ?? [] { walk(c, d + 1) }
        }
        walk((w ?? window).contentView!, 0); for v in views(w) { walk(v, 0) }
        return found
    }
    func element(_ label: String, role: String? = nil, in w: NSWindow? = nil) -> Element? { elements(w).first { ($0.label == label || $0.value == label) && (role == nil || $0.role == role) } }
    func texts(_ w: NSWindow? = nil) -> [String] { elements(w).filter { $0.role == "AXStaticText" }.map { $0.value.isEmpty ? $0.label : $0.value }.filter { !$0.isEmpty } }
    func says(_ part: String, in w: NSWindow? = nil) -> Bool { elements(w).contains { $0.label.contains(part) || $0.value.contains(part) } }

    // MARK: Doing

    func mouse(_ t: NSEvent.EventType, _ p: NSPoint, _ w: NSWindow) {
        if t == .leftMouseDown || t == .rightMouseDown { clicks += 1 }
        NSApp.sendEvent(NSEvent.mouseEvent(with: t, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: clicks, clickCount: t == .mouseMoved ? 0 : 1, pressure: t == .leftMouseUp ? 0 : 1)!)
    }
    /// Clicks a point measured from the window's top left.
    func click(_ x: CGFloat, _ y: CGFloat, _ w: NSWindow? = nil) {
        let w = w ?? window, p = NSPoint(x: x, y: w.frame.height - y)
        for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] { mouse(t, p, w); spin(0.08) }
    }
    func drag(from a: CGPoint, to b: CGPoint, steps: Int = 12) {
        func at(_ p: CGPoint) -> NSPoint { NSPoint(x: p.x, y: window.frame.height - p.y) }
        mouse(.mouseMoved, at(a), window); spin(0.3)
        mouse(.leftMouseDown, at(a), window); spin(0.08)
        for i in 1...steps { let f = CGFloat(i) / CGFloat(steps); mouse(.leftMouseDragged, at(CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)), window); spin(0.03) }
        mouse(.leftMouseUp, at(b), window); spin(0.4)
    }
    @discardableResult func press(_ label: String, in w: NSWindow? = nil, role: String? = "AXButton") -> Bool {
        guard let e = element(label, role: role, in: w) else { check(false, "there is a “\(label)” to press", "\(elements(w).filter { $0.role == "AXButton" }.map(\.label))"); return false }
        let win = w ?? window, p = win.convertPoint(fromScreen: NSPoint(x: e.frame.midX, y: e.frame.midY))
        click(p.x, win.frame.height - p.y, win); spin(0.4); return true
    }
    func key(_ code: UInt16, _ chars: String, _ mods: NSEvent.ModifierFlags = []) {
        for t in [NSEvent.EventType.keyDown, .keyUp] { NSApp.sendEvent(NSEvent.keyEvent(with: t, location: .zero, modifierFlags: mods, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: chars, charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code)!) }
        spin(0.15)
    }
    func searchBox() -> NSTextField? { views().compactMap { $0 as? NSTextField }.first { ($0.placeholderString ?? $0.placeholderAttributedString?.string ?? "").hasPrefix("Search") } }
    func type(_ text: String) {
        guard let f = searchBox() else { return print("no search box") }
        window.makeFirstResponder(f); f.currentEditor()?.selectAll(nil); f.currentEditor()?.insertText(text)
    }
    func open(_ name: String) { type(name); spin(0.6); searchBox()?.currentEditor()?.insertNewline(nil); wait(6) { window.title == name || window.title.hasPrefix(name) }; spin(2.2) }

    /// Waits until the window keeps up, because clicks can get lost while a busy Mac is still opening it. Then spends one on the empty title bar.
    func warmUp() {
        var calm = 0
        for _ in 0..<400 where calm < 10 { let start = Date.now; spin(0.04); calm = Date.now.timeIntervalSince(start) < 0.08 ? calm + 1 : 0 }
        click(500, 8); spin(0.4)
    }
    func hover(_ x: CGFloat, _ y: CGFloat) { mouse(.mouseMoved, NSPoint(x: x, y: window.frame.height - y), window); spin(0.25) }

    /// Where the US map is drawn, worked out from what VoiceOver is told about two states.
    func usLayout() -> (scale: CGFloat, x: CGFloat, y: CGFloat) {
        let all = elements(), ks = StateAtlas.shared["KS"]!.mapPath.boundingRect
        let f = all.first { $0.label.hasPrefix("Kansas:") }!.frame
        let s = f.width / ks.width
        return (s, f.minX - window.frame.minX - ks.minX * s, window.frame.maxY - f.maxY - ks.minY * s)
    }
    func usPoint(_ code: String, _ l: (scale: CGFloat, x: CGFloat, y: CGFloat)) -> CGPoint { let p = StateAtlas.shared[code]!.labelPoint; return CGPoint(x: l.x + p.x * l.scale, y: l.y + p.y * l.scale) }
    /// Where a small state's label sits (standard text size).
    func chipPoint(_ code: String, _ l: (scale: CGFloat, x: CGFloat, y: CGFloat)) -> CGPoint? {
        let w: CGFloat = 11 * 4.2, h: CGFloat = 11 * 1.8
        if let i = ["VT", "NH"].firstIndex(of: code) { let b = StateAtlas.shared["VT"]!.mapPath.boundingRect; return CGPoint(x: l.x + b.minX * l.scale + 29 - w / 2 - CGFloat(1 - i) * (w + 6), y: l.y + b.minY * l.scale - 26) }
        guard let i = ["MA", "RI", "CT", "NJ", "DE", "MD", "DC"].firstIndex(of: code) else { return nil }
        return CGPoint(x: l.x + l.scale + 9 + w / 2, y: usPoint("MA", l).y + 18 + CGFloat(i) * (h + 5))
    }
    func back() { if window.title != "Campadre" { press("US map"); wait(4) { window.title == "Campadre" }; spin(0.9) } }
}
