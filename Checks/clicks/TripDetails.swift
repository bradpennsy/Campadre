import AppKit
import SwiftUI
import MapKit
// The fixes from the second screen review, on made-up trips. Drives come from a stand-in: 60 mph as the crow flies.
@MainActor var caught: NSMenu?
@MainActor var wantedItem: String?
@main struct Main { @MainActor static func main() {
    let part = CommandLine.arguments[3], live = ["search", "fresh"].contains(part)
    if part.hasPrefix("still") { let on: @convention(block) (AnyObject) -> Bool = { _ in part == "still" }; method_setImplementation(class_getInstanceMethod(NSWorkspace.self, #selector(getter: NSWorkspace.accessibilityDisplayShouldReduceMotion))!, imp_implementationWithBlock(on)) }
    let k = live ? Kit() : Kit(find: { a, b in let m = MKMapPoint(a).distance(to: MKMapPoint(b)); return Drive(seconds: m / 18, meters: m, line: [[a.latitude, a.longitude], [b.latitude, b.longitude]]) })
    let p = k.planner, s = k.store, today = CalendarDay.today
    k.fillTrip()
    func st(_ n: String, _ c: String, _ a: Double, _ b: Double, _ t: Int?, _ nights: Int, _ booked: Int? = nil) -> Stop { Stop(stateCode: c, name: n, latitude: a, longitude: b, typeID: t.map { s.data.types[$0].id }, nights: nights, booked: booked.map { today.adding($0) }) }
    if part == "scroll" { s.update { d in
        d.trips[0].start = today.adding(-28); let old = (0 ..< 6).map { i in Place(stateCode: "TX", typeID: d.types[1].id, name: "Old stop \(i + 1)", latitude: 30 + Double(i) * 0.4, longitude: -97 - Double(i) * 0.4, arrival: today.adding(-28 + i * 3), departure: today.adding(-25 + i * 3)) }
        d.places += old; d.trips[0].stops = old.map { Stop($0) } + d.trips[0].stops }; s.history.clear() }
    if part == "past" { s.update { d in
        for (i, days) in [(-14, -11), (-8, -5)].enumerated() { let j = d.places.count - 3 + i; d.places[j].arrival = today.adding(days.0); d.places[j].departure = today.adding(days.1) }
        d.trips[0].start = today.adding(-14); let j = d.places.count - 1; d.places[j].arrival = today.adding(-5); d.places[j].departure = today.adding(-2) }; s.history.clear() }
    if part == "tail" { s.update { d in d.trips[0].stops = Array(d.trips[0].stops.prefix(3)); let j = d.places.count - 1; d.places[j].departure = today; d.places[j].arrival = today.adding(-1); d.places.append(Place(stateCode: "NM", typeID: d.types[2].id, name: "Tucumcari", latitude: 35.17, longitude: -103.72, arrival: today, departure: today.adding(2))) }; s.history.clear() }
    if ["answers", "small", "smalltype"].contains(part) { s.update { d in d.trips[0].stops[3].booked = today; if part == "smalltype" { d.trips[0].stops[3].typeID = nil } }; s.history.clear() }
    if part == "fresh" { s.update { d in d.home = StartPoint(name: "1 Arrowhead Dr", address: "Kansas City, MO", latitude: 39.0489, longitude: -94.4839); d.trips = [Trip(name: "Summer", start: today.adding(60), end: today.adding(80))] }; s.history.clear() }
    UserDefaults.standard.set(["answers", "us"].contains(part) ? "visited" : "trips", forKey: "mode")
    if part == "smallus" { s.update { d in d.trips[0].stops[3].booked = today; for i in 0 ..< 6 { d.types.append(StayType(name: "Other \(i + 1)", colorHex: "35772A")) }; d.trips[0].stops[3].typeID = nil }; s.history.clear(); UserDefaults.standard.set("visited", forKey: "mode") }
    if part.hasPrefix("small") { k.window.setContentSize(NSSize(width: 1240, height: 652)) } else if part != "scroll" { k.window.setContentSize(NSSize(width: 1240, height: 1050)) }
    k.window.orderBack(nil); k.spin(2.5); if part != "us" { k.warmUp() }
    func trip() -> Trip { p.trip! }
    func names() -> [String] { trip().stops.map(\.name) }
    func top(_ e: Kit.Element) -> CGFloat { k.window.frame.maxY - e.frame.maxY }
    func rowElement(_ name: String) -> Kit.Element? { k.elements().filter { $0.label.hasPrefix(name + ",") }.min { $0.frame.minX < $1.frame.minX } }
    /// Whether a stop's line is in the visible part of the list.
    func sees(_ name: String) -> Bool { rowElement(name).map { top($0) > 60 && k.window.frame.maxY - $0.frame.minY < k.window.frame.height - 40 } ?? false }
    func row(_ name: String) { guard let e = rowElement(name) else { return k.check(false, "row \(name)", "\(k.elements().filter { $0.role == "AXButton" }.map(\.label))") }
        let q = k.window.convertPoint(fromScreen: NSPoint(x: e.frame.minX + 80, y: e.frame.midY)); k.click(q.x, k.window.frame.height - q.y); k.spin(0.6) }
    func typeIn(_ prompt: String, _ text: String, _ w: NSWindow? = nil) { let w = w ?? k.window; guard let f = k.views(w).compactMap({ $0 as? NSTextField }).first(where: { $0.isEditable && ($0.placeholderString ?? $0.placeholderAttributedString?.string ?? "") == prompt }) else { return k.check(false, "field \(prompt)") }; w.makeFirstResponder(f); f.currentEditor()?.selectAll(nil); f.currentEditor()?.insertText(text); k.spin(0.4) }
    // Menus are caught as they open, and their items chosen without showing them.
    NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) { n in nonisolated(unsafe) let m = n.object as? NSMenu; MainActor.assumeIsolated { caught = m; RunLoop.main.add(Timer(timeInterval: 0.05, repeats: false) { _ in MainActor.assumeIsolated { caught?.cancelTrackingWithoutAnimation() } }, forMode: .common) } }
    /// Opens the menu with this name and picks an item from it. Returns what it offered.
    @discardableResult func menu(_ label: String, choose title: String? = nil, in w: NSWindow? = nil) -> [String] {
        let w = w ?? k.window; caught = nil
        guard let e = k.elements(w).first(where: { $0.label.hasPrefix(label) && $0.role != "AXStaticText" }) else { k.check(false, "a menu “\(label)”", "\(k.elements(w).filter { $0.role.contains("Menu") || $0.role.contains("Pop") }.map { "\($0.role) \($0.label) \($0.value)" })"); return [] }
        let q = w.convertPoint(fromScreen: NSPoint(x: e.frame.midX, y: e.frame.midY)); k.click(q.x, w.frame.height - q.y, w); k.spin(0.5); guard let m = caught else { k.check(false, "“\(label)” opens", "\(e.role) \(e.frame)"); return [] }
        m.delegate?.menuNeedsUpdate?(m); m.update(); let names = m.items.filter { !$0.isSeparatorItem }.map { $0.title + ($0.isEnabled ? "" : " (off)") }
        if let title { guard let i = m.items.firstIndex(where: { $0.title == title }) else { k.check(false, "“\(title)” in “\(label)”", "\(names)"); return names }; m.performActionForItem(at: i); k.spin(0.8) }
        return names }
    func mapView() -> MKMapView? { k.views().compactMap { $0 as? MKMapView }.first }
    func point(_ lat: Double, _ lon: Double) -> CGPoint { let m = mapView()!; let q = m.convert(m.convert(CLLocationCoordinate2D(latitude: lat, longitude: lon), toPointTo: m), to: nil); return CGPoint(x: q.x, y: k.window.frame.height - q.y) }
    switch part {
    case "gap":
        let free = k.elements().first { $0.role == "AXButton" && $0.label.lowercased() == "add a stop between chaco culture and mather campground" }; k.check(free != nil, "the free nights have a button of their own", "\(k.elements().filter { $0.label.lowercased().hasPrefix("add a stop") }.map(\.label))")
        if let free { let q = k.window.convertPoint(fromScreen: NSPoint(x: free.frame.midX, y: free.frame.midY)); k.click(q.x, k.window.frame.height - q.y); k.spin(2) }; k.check(k.says("To stop between Chaco Culture and Mather Campground"), "it says where the stop will go")
        k.click(785, 535); k.spin(1.5); k.check(k.says("\(Itinerary.Day.short(today.adding(4))) – ") && k.says("1 night"), "the new stop's panel says which days it gets", "\(k.texts().suffix(14))"); typeIn("Optional", "Page"); k.shot("panel")
        k.press("Add Stop"); k.spin(0.8); k.check(names()[4...6] == ["Chaco Culture", "Page", "Mather Campground"], "it lands in the gap", "\(names())"); k.check(k.says("Added Page, "), "and it says so")
        row("Santa Fe"); k.press("Add a Stop"); k.spin(0.5); k.check(k.says("after Santa Fe"), "with a stop open, a new one goes after it", "\(k.texts().filter { $0.hasPrefix("Click") })"); k.click(785, 535); k.spin(1.2); typeIn("Optional", "Taos")
        let offered = menu("Comes after", choose: "Las Vegas"); k.check(offered == ["Amarillo", "Santa Fe", "Chaco Culture", "Page", "Mather Campground", "Las Vegas", "San Diego"], "the panel lists every stop it can come after", "\(offered)")
        k.press("Add Stop"); k.spin(0.8); k.check(names().suffix(3) == ["Las Vegas", "Taos", "San Diego"], "and puts it after the one picked", "\(names())")
        row("Taos"); menu("Comes after", choose: "Santa Fe"); k.check(names()[3...4] == ["Santa Fe", "Taos"], "a stop already added moves the same way", "\(names())"); s.history.undo(); k.spin(0.4); k.check(names().suffix(3) == ["Las Vegas", "Taos", "San Diego"], "and Undo puts it back")
        k.press("Done"); k.spin(0.3); k.press("Add a Stop"); k.spin(0.4); k.click(700, 300); k.spin(1.2); typeIn("Optional", "Last"); k.press("Add Stop"); k.spin(0.6); k.check(names().last == "Last", "with nothing open, it goes at the end", "\(names())")
    case "maybe":
        row("White Sands"); k.press("Add to Trip"); k.spin(0.8); k.check(names().last == "White Sands" && k.says("Added White Sands, "), "Add to Trip says which days it got", "\(k.texts().filter { $0.contains("Added") })"); k.check(k.element("Comes after", role: nil) != nil && p.selection == trip().stops.last!.id, "and stays open, so it can go somewhere else"); menu("Comes after", choose: "Amarillo"); k.check(names()[3] == "White Sands", "in one step", "\(names())")
    case "scroll":
        k.check(sees("Amarillo") && sees("Santa Fe"), "a long trip opens at tonight's stop, with the next one in view", "\(rowElement("Amarillo").map { top($0) } ?? -1)"); k.check(k.says("Desert loop, trip options"), "and the trip's name still shows"); k.shot("open")
        p.select(trip().stops.last!.id); k.spin(1); k.check(sees("San Diego"), "picking a stop on the map scrolls the list to it"); p.select(trip().stops.first!.id); k.spin(1); k.check(sees("Old stop 1"), "wherever it is")
    case "past":
        k.check(k.says("3 nights with no stop"), "nights without a stop are listed", "\(k.texts().filter { $0.contains("no stop") })"); s.update("Add Place") { $0.places.append(Place(stateCode: "AR", typeID: s.data.types[4].id, name: "Eureka Springs", latitude: 36.4, longitude: -93.74, arrival: today.adding(-11), departure: today.adding(-8))) }; k.spin(0.8)
        k.check(k.says("Eureka Springs"), "a pin for those nights is offered"); k.shot("offer"); k.press("Add Eureka Springs to this trip"); k.spin(0.8); k.check(names()[1] == "Eureka Springs" && !k.says("3 nights with no stop") && s.data.places.count == 7, "one click puts it in the trip, on its days", "\(names())"); s.history.undo(); k.spin(0.4); s.history.undo(); k.spin(0.5)
        k.press("Add a stop between Bennett Spring State Park and Devil's Den State Park"); k.spin(2); k.check(k.says("Where did you stay"), "without a pin, it asks where they stayed", "\(k.texts().filter { $0.contains("Click") })"); k.click(785, 535); k.spin(1.5); typeIn("Optional", "Branson"); k.shot("past")
        k.check(k.element("Add Stop", role: "AXButton")?.enabled == false && k.says("What did you do there?"), "it has to be said what they did there"); k.press("Stayed in a hotel", role: nil); k.spin(0.3); k.press("Add Stop"); k.spin(1)
        k.check(names()[1] == "Branson" && trip().madeCount == 4 && s.data.places.last?.arrival == today.adding(-11) && s.data.places.last?.departure == today.adding(-8), "it's in the trip and on the map, for those nights", "\(names()) \(String(describing: s.data.places.last))"); s.history.undo(); k.spin(0.5); k.check(names().count == 8 && s.data.places.count == 6, "one Undo takes both back")
    case "tail":
        k.check(k.says("Tucumcari"), "a stay after the last stop is offered too"); k.press("Add Tucumcari to this trip"); k.spin(0.8); k.check(names().last == "Tucumcari" && k.says("Tonight"), "and becomes tonight's stop", "\(names())")
    case "move":
        k.press("Show Whole Trip"); k.spin(1.5); row("Santa Fe"); let was = trip().stops[3].latitude; k.press("Move on Map"); k.spin(0.4); k.check(k.says("Click where Santa Fe should go"), "it asks for the new spot"); k.shot("moving"); k.press("Cancel"); k.spin(0.3); k.check(!k.says("Click where Santa Fe should go") && p.selection == trip().stops[3].id, "Cancel stops that and keeps the stop open")
        k.press("Move on Map"); k.spin(0.3); let to = point(34, -106.5); k.click(to.x, to.y); k.spin(1); let moved = trip().stops[3]; k.check(abs(moved.latitude - 34) < 0.4 && moved.latitude != was && moved.name == "Santa Fe" && names().count == 8 && p.selection == moved.id, "a click moves it, name and all", "\(moved)"); s.history.undo(); k.spin(0.4); k.check(trip().stops[3].latitude == was, "and Undo puts it back")
        k.spin(0.5); let a = point(35.687, -105.938), b = point(37.2, -104.2); k.drag(from: a, to: b); k.spin(0.8); let dragged = trip().stops[3]; k.check(abs(dragged.latitude - 37.2) < 0.4 && dragged.stateCode == "CO", "it can be dragged there too", "\(dragged.latitude) \(dragged.longitude) \(dragged.stateCode)"); s.history.undo(); k.spin(0.4)
        k.press("Move on Map"); let sea = point(29, -108); print("   sea", sea, StateAtlas.shared.state(at: CLLocationCoordinate2D(latitude: 29, longitude: -108))?.code ?? "none"); k.click(sea.x, sea.y); k.spin(0.6); k.shot("sea"); print("   notice", p.notice?.text ?? "none", "moving", p.isMoving); k.check(trip().stops[3].latitude == was && k.says("didn't move"), "a spot at sea leaves it where it is"); k.press("Done"); k.spin(0.3); let c = point(33, -100); k.click(c.x, c.y); k.spin(1); k.check(p.draft != nil && names().count == 8, "then clicks start new stops again")
    case "small", "smalltype", "smallus":
        let h = k.window.frame.height; var all = k.elements(); func at(_ l: String) -> CGFloat { all.first { $0.label == l }.map { k.window.frame.maxY - $0.frame.minY } ?? -1 }
        k.check(k.window.frame.height <= 700, "the window is small", "\(h)"); if ProcessInfo.processInfo.environment["DUMP"] != nil { for v in k.views() where v.frame.width > 200 && v.convert(v.bounds, to: nil).minX < 100 && v.frame.width < 600 { let f = v.convert(v.bounds, to: nil); if String(describing: type(of: v)).contains("Scroll") || String(describing: type(of: v)).contains("Hosting") && v.frame.height > 100 { print("  V", String(describing: type(of: v)).prefix(60), Int(f.minX), Int(h - f.maxY), Int(f.width), Int(f.height), "fit", Int(v.fittingSize.height)) } } }; if part != "small" { k.press("Yes"); k.spin(1); k.check(k.window.attachedSheet != nil && k.says("What are you doing at Santa Fe?", in: k.window.attachedSheet), "it asks what they're doing there in a window of its own"); if let w = k.window.attachedSheet { k.shot("type", w); print("   question is", Int(w.frame.height), "tall") }; k.spin(0.3); all = k.elements() }
        for l in ["Help", "Settings", part == "smallus" ? "Add Visit Type" : "Add a Stop"] { k.check(at(l) > 100 && at(l) < h - 5, "\(l) is in the window", "\(at(l)) of \(h)") }; let sw = all.first { $0.label == "Trips" && $0.role.contains("Radio") }; k.check((sw.map { top($0) } ?? 0) > 40, "the Visited and Trips switch is clear of the title bar", "\(sw.map { top($0) } ?? -1)"); k.shot("small")
        if part != "small", let w = k.window.attachedSheet { k.press("Boondocked", in: w); k.spin(0.8); k.check(k.window.attachedSheet == nil && trip().stops[3].isMade, "picking one puts it on the map") }
    case "answers":
        k.check(k.window.title == "Campadre" && k.says("Did you make it to Santa Fe?"), "it asks on the Visited side"); k.press("Skipped It"); k.spin(0.6); k.check(k.says("Moved Santa Fe to Maybe."), "Skipped It says what happened"); k.shot("us"); k.press("Undo"); k.spin(0.6); k.check(k.says("Did you make it to Santa Fe?") && !k.says("Moved Santa Fe"), "with an Undo")
        k.open("Missouri"); k.press("Yes"); k.spin(0.6); k.check(k.says("Santa Fe is on your map now."), "Yes says so inside a state too"); k.shot("state"); s.history.undo(); k.spin(0.5); k.press("Not Yet"); k.spin(0.5); k.check(k.says("ask about Santa Fe again tomorrow"), "Not Yet says it will ask tomorrow"); k.back(); k.check(!k.says("again tomorrow"), "and that goes away when they move on")
    case "options":
        let ahead = menu("Options for Santa Fe"); k.check(ahead == ["Move Up (off)", "Move Down", "Add a Stop After This", "Move to Maybe", "Remove from Trip"], "every stop ahead has a menu that shows", "\(ahead)"); menu("Options for Santa Fe", choose: "Move Down"); k.check(names()[4] == "Santa Fe", "and it works", "\(names())"); s.history.undo(); k.spin(0.4)
        let made = menu("Options for Bennett"); k.check(made == ["Remove from Trip"], "so do the ones made", "\(made)"); let maybe = menu("Options for White Sands"); k.check(maybe == ["Add to Trip", "Remove"], "and Maybe", "\(maybe)"); k.shot("options"); row("Santa Fe"); k.shot("picked")
    case "fresh":
        k.spin(4); let r = mapView()!.region; k.check(r.span.longitudeDelta > 35 && abs(r.center.longitude + 98) < 5, "an empty trip shows the whole country", "\(r)"); k.shot("fresh")
        p.newTrip(); k.spin(0.8); if let w = k.window.attachedSheet { for l in ["Start date", "End date", "Starting point"] { k.check(k.says(l, in: w), "the form says \(l)", "\(k.texts(w))") }; k.shot("form", w); k.press("Cancel", in: w) }; k.spin(0.5); let y = "\(today.adding(60).year)"; k.check(k.texts().contains { $0.contains(" to about ") && $0.contains(y) }, "the trip's dates have the year", "\(k.texts().filter { $0.contains("about") })")
        let all = menu("Summer, trip options"); k.check(all.first.map { $0.contains("Summer") && $0.contains(y) } ?? false, "and so does the list of trips", "\(all)")
    case "leaving":
        row("Santa Fe"); let e = k.elements().first { $0.label.hasPrefix("Leaving:") }; k.check(e != nil && e!.label.contains(today.adding(3).date.formatted(date: .long, time: .omitted)), "the panel shows the day they leave", e?.label ?? "none"); if let e { let q = k.window.convertPoint(fromScreen: NSPoint(x: e.frame.midX, y: e.frame.midY)); k.click(q.x, k.window.frame.height - q.y); k.spin(0.8) }
        guard let pop = k.others().first(where: { String(describing: type(of: $0)).contains("Popover") }) else { k.check(false, "the calendar opens", "\(k.others())"); break }; k.shot("calendar", pop); k.check(!k.says("Clear", in: pop), "it can't be cleared"); guard let d = k.views(pop).compactMap({ $0 as? NSDatePicker }).first else { k.check(false, "a date"); break }; d.dateValue = today.adding(5).date; _ = d.sendAction(d.action, to: d.target); k.spin(0.3); k.press("Done", in: pop); k.spin(0.5)
        k.check(trip().stops[3].nights == 4, "a new leaving date changes the nights", "\(trip().stops[3].nights)"); k.press("It's booked", role: nil); k.spin(0.3); k.check(k.says("Confirmation") && !k.texts().contains("Number"), "the booking asks for its confirmation"); k.shot("booked")
    case "keys":
        row("Santa Fe"); k.key(125, "\u{F701}", [.numericPad, .function]); k.spin(0.5); k.check(p.selection == trip().stops[4].id, "the down arrow goes to the next stop", "\(p.selected?.name ?? "none")"); k.key(126, "\u{F700}", [.numericPad, .function]); k.key(126, "\u{F700}", [.numericPad, .function]); k.spin(0.5); k.check(p.selection == trip().stops[2].id, "the up arrow goes back", "\(p.selected?.name ?? "none")")
        k.key(125, "\u{F701}", [.numericPad, .function]); k.spin(0.3); k.key(51, "\u{7F}"); k.spin(0.5); k.check(!names().contains("Santa Fe") && k.says("Removed Santa Fe"), "Delete removes the picked stop and says so", "\(names())"); s.history.undo(); k.spin(0.4)
        row("Santa Fe"); typeIn("Optional", "Santa Fe!"); k.key(51, "\u{7F}"); k.spin(0.3); k.check(names().contains("Santa Fe"), "while typing, Delete only deletes a letter", "\(names())")
    case "us":
        k.window.makeKeyAndOrderFront(nil); k.window.orderBack(nil); k.spin(0.5); for _ in 0 ..< 2 { k.key(125, "\u{F701}", [.numericPad, .function]) }; k.spin(0.4); let at = k.texts().filter { ["Kansas", "Oklahoma"].contains($0) }; k.check(at == ["Oklahoma"], "arrow keys work on the US map right away", "\(at) first: \(String(describing: k.window.firstResponder))"); k.key(36, "\r"); k.wait(4) { k.window.title == "Oklahoma" }; k.check(k.window.title == "Oklahoma", "and Return opens a state", k.window.title)
    case "still", "stillnot":
        k.press("Show Whole Trip"); k.spin(2); let far = mapView()!.region.span.longitudeDelta; p.look = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 38.573, longitude: -109.549), latitudinalMeters: 160_000, longitudinalMeters: 160_000)
        var widths: [Double] = []; for _ in 0 ..< 40 { k.spin(0.03); widths.append(mapView()!.region.span.longitudeDelta) }; k.spin(1); let near = mapView()!.region.span.longitudeDelta; let between = widths.filter { $0 < far * 0.95 && $0 > near * 1.05 }.count; print("   from \(far) to \(near), in between: \(between)")
        k.check(near < far / 3, "the map moves"); k.check(part == "still" ? between <= 1 : between > 2, part == "still" ? "with Reduce Motion on it goes straight there" : "with it off it glides", "\(between)")
    case "search":
        p.look = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 38.573, longitude: -109.549), latitudinalMeters: 160_000, longitudinalMeters: 160_000); k.spin(3); k.type("campground"); k.spin(1.5); k.wait(15) { !k.says("Searching") }; k.spin(0.5); k.shot("near")
        func list() -> [String] { k.elements().filter { $0.role == "AXButton" && $0.frame.width > 300 && $0.frame.minX > k.window.frame.minX + 400 && top($0) > 50 && top($0) < 420 }.map { $0.label.replacingOccurrences(of: "\n", with: ", ") } }
        let near = list(); k.check(near.count >= 5 && near.prefix(5).allSatisfy { $0.contains("UT") || $0.contains("CO") }, "“campground” finds the ones near the map", "\(near)"); k.type("Santa Fe"); k.spin(1.5); k.wait(15) { !k.says("Searching") }; k.spin(0.5); let far = list(); k.check(far.first?.contains("Santa Fe, NM") ?? false, "a town far away still comes first by name", "\(far)")
    default: k.check(false, "no part \(part)")
    }
    k.finish()
} }
