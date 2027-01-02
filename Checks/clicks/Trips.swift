import AppKit
import SwiftUI
import MapKit
// Clicks through trips on a made-up map. Drives come from a stand-in: 60 mph as the crow flies.
@MainActor final class Net { var online = true }
@main struct Main { @MainActor static func main() {
    let net = Net()
    let k = Kit(find: { a, b in
        guard await net.online else { throw URLError(.notConnectedToInternet) }
        let m = MKMapPoint(a).distance(to: MKMapPoint(b)); return Drive(seconds: m / 18, meters: m, line: [[a.latitude, a.longitude], [b.latitude, b.longitude]])
    })
    let part = k.part, p = k.planner, s = k.store, today = CalendarDay.today
    if part == "offline" { net.online = false }
    if part == "new" { k.fill() } else { k.fillTrip() }
    if part == "pins" { s.update { $0.trips = [] }; s.history.clear() }
    if part == "catchup" { s.update { d in
        func st(_ n: String, _ c: String, _ a: Double, _ b: Double, _ t: Int?, _ nights: Int) -> Stop { Stop(stateCode: c, name: n, latitude: a, longitude: b, typeID: t.map { d.types[$0].id }, nights: nights) }
        d.places = []; d.trips = [Trip(name: "Away", start: today.adding(-8), end: today.adding(9), stops: [st("First", "KS", 38.5, -98.2, 1, 2), st("Second", "OK", 35.5, -97.5, 4, 3), st("Third", "TX", 33.0, -99.9, nil, 2), st("Fourth", "NM", 35.1, -106.6, 1, 4), st("Fifth", "AZ", 35.2, -111.6, 1, 2)])] }; s.history.clear() }
    UserDefaults.standard.set("trips", forKey: "mode")
    if ["here", "drag", "long"].contains(part) { k.window.setContentSize(NSSize(width: 1240, height: 1050)) }
    k.window.orderBack(nil); k.spin(2.5); k.warmUp()
    func trip() -> Trip { p.trip! }
    func names() -> [String] { trip().stops.map(\.name) }
    func row(_ name: String) { guard let e = k.elements().filter({ $0.label.hasPrefix(name + ",") }).min(by: { $0.frame.minX < $1.frame.minX }) else { return k.check(false, "row \(name)", "\(k.elements().filter { $0.role == "AXButton" }.map(\.label))") }
        let q = k.window.convertPoint(fromScreen: NSPoint(x: e.frame.minX + 80, y: e.frame.midY)); k.click(q.x, k.window.frame.height - q.y); k.spin(0.5) }
    func at(_ name: String) -> CGPoint { let e = k.elements().filter { $0.label.hasPrefix(name + ",") }.min { $0.frame.minX < $1.frame.minX }!; let q = k.window.convertPoint(fromScreen: NSPoint(x: e.frame.minX + 90, y: e.frame.midY)); return CGPoint(x: q.x, y: k.window.frame.height - q.y) }
    func typeIn(_ prompt: String, _ text: String, _ w: NSWindow? = nil) { let w = w ?? k.window; guard let f = k.views(w).compactMap({ $0 as? NSTextField }).first(where: { $0.isEditable && ($0.placeholderString ?? $0.placeholderAttributedString?.string ?? "") == prompt }) else { return k.check(false, "field \(prompt)", "\(k.views(w).compactMap { ($0 as? NSTextField)?.placeholderString })") }; w.makeFirstResponder(f); f.currentEditor()?.selectAll(nil); f.currentEditor()?.insertText(text); k.spin(0.4) }
    switch part {
    case "new":
        k.check(k.says("Plan a trip") && !k.says("Start from These Pins"), "with one dated pin it only offers a new trip"); k.press("New Trip…"); k.spin(0.8)
        guard let sheet = k.window.attachedSheet else { k.check(false, "the form opens"); break }
        typeIn("Optional", "Desert loop", sheet); k.press("Create Trip", in: sheet); k.spin(1)
        k.check(p.trip?.name == "Desert loop" && k.window.title == "Desert loop" && k.window.attachedSheet == nil, "the trip is made and showing", k.window.title); k.check(k.says("Add an End Date…") && k.says("Click Add a Stop"), "it says what to do next")
        k.press("Add a Stop"); k.check(k.says("Click where you want to stop"), "Add a Stop asks for a spot")
        k.click(760, 400); k.spin(1.2); k.check(p.draft != nil && s.data.trips[0].stops.isEmpty, "clicking the map starts a stop without adding it"); let first = p.draft?.latitude
        k.click(700, 330); k.spin(1); k.check(p.draft != nil && p.draft?.latitude != first, "clicking again moves it"); k.wait(5) { p.draft?.name.isEmpty == false }; print("   suggested name:", p.draft?.name ?? "-")
        typeIn("Optional", "Camp one"); k.press("One more night at Camp one"); k.press("Add Stop"); k.spin(0.8)
        k.check(names() == ["Camp one"] && trip().stops.first?.nights == 2 && trip().stops[0].typeID == nil, "Add Stop adds it", "\(trip().stops)"); k.check(!k.says("Add a stop") && p.selection == nil, "and the panel closes")
        k.check(!s.data.places.contains { $0.name == "Camp one" } && s.data.markedStates.count == 11, "a planned stop is not on the visited map", "\(s.data.markedStates.count)")
        k.type("Moab, UT"); k.wait(8) { k.says("Moab") }; k.spin(1.5); k.shot("search"); k.searchBox()?.currentEditor()?.insertNewline(nil); k.wait(8) { p.draft != nil }; k.spin(1); k.check(p.draft?.stateCode == "UT" && p.draft?.name.hasPrefix("Moab") == true, "search starts a stop too", "\(p.draft?.name ?? "no draft"); it says \(k.texts().filter { $0.contains("Find") || $0.contains("Could") || $0.contains("Search") || $0.contains("Moab") })")
        k.press("Add to Maybe"); k.spin(0.5); k.check(trip().maybe.count == 1 && names() == ["Camp one"], "Maybe keeps it out of the plan"); s.history.undo(); k.spin(0.3); k.check(trip().maybe.isEmpty, "and Undo takes it back")
        k.click(760, 400); k.spin(1); k.press("Cancel"); k.check(p.draft == nil && names() == ["Camp one"], "Cancel adds nothing")
    case "pins":
        k.check(k.says("You have 3 pins in a row"), "it finds the three pins in a row"); k.press("Start from These Pins"); k.spin(0.8); if let sheet = k.window.attachedSheet { k.press("Create Trip", in: sheet) }; k.spin(1)
        k.check(names().count == 3 && trip().madeCount == 3 && s.data.places.count == 6, "the trip has them, and no pins were added", "\(names()) \(s.data.places.count)"); k.check(k.says(", tonight"), "tonight's stop is marked"); k.check(trip().start == today.adding(-7), "it starts with the first pin")
        row("Bennett Spring State Park"); k.check(k.says("Open Its Pin") && !k.says("One more night at Bennett Spring State Park"), "an old stop can only be opened"); k.press("Open Its Pin"); k.spin(3)
        k.check(k.window.title == "Missouri" && k.pin.place?.name == "Bennett Spring State Park", "Open Its Pin goes to the pin", "\(k.window.title) \(k.pin.place?.name ?? "-")"); k.shot("pin")
        typeIn("Optional", "Bennett Spring!"); k.spin(0.3); k.check(k.pin.hasChanges, "the pin has changes"); k.press("Trips", role: nil); k.spin(1)
        k.check(k.window.attachedSheet != nil && k.window.title == "Missouri", "going to Trips asks about them first"); if let a = k.window.attachedSheet { k.shot("ask", a); k.press("Save", in: a) }; k.spin(1.5)
        k.check(k.window.title == "December trip" || k.window.title.hasSuffix("trip"), "then goes there", k.window.title); k.check(k.says("Bennett Spring!"), "with the pin's new name")
        k.press("Visited", role: nil); k.spin(1.5); k.check(k.window.title == "Missouri", "Visited comes back to the same state", k.window.title); k.back(); k.check(k.window.title == "Campadre", "and US map still goes back")
    case "nights":
        k.check(k.says("7 nights free"), "7 nights are free at first"); row("Santa Fe"); k.check(p.selection == trip().stops[3].id, "clicking a stop opens it")
        k.press("One more night at Santa Fe"); k.press("One more night at Santa Fe"); k.spin(0.3); k.check(trip().stops[3].nights == 4 && p.plan!.days[4].arrival == today.adding(5), "more nights move the unbooked stop after it", "\(p.plan!.days[4].arrival)"); k.check(p.plan!.days[5].arrival == today.adding(6), "and leave the booked one")
        k.press("One more night at Santa Fe"); k.spin(0.3); k.check(k.says("1 night too many before this booking") && k.says("1 night too many"), "one more shows it doesn't fit"); k.shot("over"); row("Mather Campground"); k.check(k.says("The stops before it run 1 night past this day"), "and the booking explains it")
        s.history.undo(); k.spin(0.3); k.check(trip().stops[3].nights == 2, "one Undo takes back the run of clicks", "\(trip().stops[3].nights)")
        k.press("It's booked", role: nil); k.spin(0.4); k.check(trip().stops[5].booked == nil && p.plan!.days[5].arrival == today.adding(4), "unbooking lets it slide up", "\(p.plan!.days[5].arrival)"); s.history.undo(); k.spin(0.3); k.check(trip().stops[5].booked == today.adding(6) && trip().stops[5].confirmation == "ABC-1234", "Undo books it again")
        typeIn("Such as 3 PM", "4 PM"); k.check(trip().stops[5].checkIn == "4 PM", "check-in saves as it's typed"); k.press("Boondocked", role: nil); k.spin(0.3); k.check(trip().stops[5].typeID == s.data.types[3].id, "so does the visit type")
        k.press("Move to Maybe"); k.spin(0.5); k.check(trip().maybe.map(\.name) == ["White Sands", "Mather Campground"] && k.says("Moved Mather Campground to Maybe."), "Move to Maybe moves it and says so"); k.press("Undo"); k.spin(0.4); k.check(names().contains("Mather Campground") && !k.says("Moved Mather"), "its Undo button puts it back")
        row("Amarillo"); k.press("One more night at Amarillo"); k.spin(0.4); k.check(s.data.places.first { $0.name == "Amarillo" }?.departure == today.adding(2) && p.plan!.days[3].arrival == today.adding(2), "staying longer tonight changes the pin and what's ahead")
    case "drag":
        let begin: @convention(block) (NSView, [NSDraggingItem], NSEvent, AnyObject) -> AnyObject? = { v, items, _, _ in nonisolated(unsafe) let i = items; MainActor.assumeIsolated { FakeDrop.items = i; FakeDrop.view = v }; return nil }
        for c in [NSView.self, NSTableView.self, NSOutlineView.self] as [NSView.Type] { if let m = class_getInstanceMethod(c, #selector(NSView.beginDraggingSession(with:event:source:))) { method_setImplementation(m, imp_implementationWithBlock(begin)) } }
        func list() -> NSOutlineView { k.views().compactMap { $0 as? NSOutlineView }.first! }
        func rowOf(_ name: String) -> Int { let l = list(); return l.row(at: l.convert(NSPoint(x: at(name).x, y: k.window.frame.height - at(name).y), from: nil)) }
        func drop(_ from: Int, above row: Int) -> Bool {
            let l = list(); guard let d = l.dataSource, let item = l.item(atRow: from), let writer = d.outlineView?(l, pasteboardWriterForItem: item) else { return false }
            let session = (NSClassFromString("NSDraggingSession") as! NSObject.Type).init() as! NSDraggingSession; d.outlineView?(l, draggingSession: session, willBeginAt: .zero, forItems: [item])
            let board = NSPasteboard(name: .init("campadre-check-\(UUID())")); board.clearContents(); board.writeObjects([writer]); let info = FakeDrop(board, l)
            defer { d.outlineView?(l, draggingSession: session, endedAt: .zero, operation: .move); board.releaseGlobally(); k.spin(0.8) }
            let ok = d.outlineView?(l, validateDrop: info, proposedItem: nil, proposedChildIndex: row) ?? []; guard ok != [] else { return false }
            return d.outlineView?(l, acceptDrop: info, item: nil, childIndex: row) ?? false }
        let l = list(); let can = (0..<l.numberOfRows).filter { r in l.item(atRow: r).flatMap { l.dataSource?.outlineView?(l, pasteboardWriterForItem: $0) } != nil }; k.check(can == ["Santa Fe", "Chaco Culture", "Mather Campground", "Las Vegas", "San Diego"].map(rowOf), "only the five stops ahead can be dragged", "\(can)")
        var done = drop(rowOf("Chaco Culture"), above: rowOf("Santa Fe")); k.check(done && names()[3...4] == ["Chaco Culture", "Santa Fe"], "dropping a stop above another reorders it", "\(done) \(names())"); k.check(s.history.undos.last?.name == "Change Order", "as one change"); s.history.undo(); k.spin(0.6)
        done = drop(rowOf("Santa Fe"), above: rowOf("Las Vegas") + 1); k.check(done && names().suffix(3) == ["Las Vegas", "Santa Fe", "San Diego"], "dragging one down works too", "\(done) \(names())"); s.history.undo(); k.spin(0.6)
        done = drop(rowOf("Chaco Culture"), above: rowOf("San Diego") + 1); k.check(done && names().suffix(2) == ["San Diego", "Chaco Culture"], "and to the very end", "\(done) \(names())"); s.history.undo(); k.spin(0.6)
        done = drop(rowOf("Santa Fe"), above: 1); k.check(!done && names().prefix(3) == ["Bennett Spring State Park", "Devil's Den State Park", "Amarillo"], "nothing goes before stops already made", "\(done) \(names())")
        UserDefaults.standard.set("visited", forKey: "mode"); k.spin(1.2); let old = s.data.types.map(\.name); done = drop(4, above: 1); k.check(done && s.data.types.map(\.name) == [old[3], old[0], old[1], old[2], old[4], old[5]], "visit types can be dragged to reorder", "\(done) \(s.data.types.map(\.name))"); s.history.undo(); UserDefaults.standard.set("trips", forKey: "mode"); k.spin(1.2)
        let was = names(); p.move(trip().stops[4].id, by: -1); k.spin(0.3); k.check(names() != was && names()[3] == was[4], "Move Up works"); p.move(trip().stops[3].id, by: 1); k.check(names() == was, "Move Down works", "\(names())"); k.check(!p.canMove(trip().stops[3].id, by: -1) && !p.canMove(trip().stops[7].id, by: 1) && p.canMove(trip().stops[3].id, by: 1), "but not past the ends")
    case "long":
        k.wait(4) { k.says("hr drive") }; let long = k.elements().filter { $0.role == "AXButton" && $0.label.hasPrefix("Add a stop between") }; print("   buttons between stops:", long.map(\.label)); guard !long.isEmpty else { k.check(false, "a long drive offers a stop"); break }
        let e = long.max { $0.frame.midY < $1.frame.midY }!; let q = k.window.convertPoint(fromScreen: NSPoint(x: e.frame.midX, y: e.frame.midY)); k.click(q.x, k.window.frame.height - q.y); k.spin(2.5)
        k.check(p.between != nil && k.says("To stop between"), "it opens the map halfway"); let gap = p.between; k.shot("halfway"); k.type("campground"); k.wait(8) { k.elements().filter { $0.role == "AXButton" && $0.label.lowercased().contains("camp") }.count > 1 }; k.spin(1); k.shot("nearby"); k.type(""); k.spin(0.5)
        k.click(785, 535); k.spin(1.2); guard let d = p.draft, let gap else { k.check(false, "a click there starts a stop"); break }
        let off = MKMapPoint(d.coordinate).distance(to: MKMapPoint(gap.halfway ?? d.coordinate)) / 1609; k.check(off < 40, "a click in the middle is near halfway", "\(off) mi"); k.press("Add Stop"); k.spin(0.6)
        let i = trip().stops.firstIndex { $0.id == d.id } ?? -1; k.check(i > 0 && (gap.from as? Stop)?.id == trip().stops[i - 1].id && trip().stops[i + 1].id == gap.to.id, "and it lands between the two", "\(names())")
        UserDefaults.standard.set(12, forKey: "longDrive"); k.spin(0.6); k.check(!k.elements().contains { $0.label == "Long drive" } && !k.elements().contains { $0.role == "AXButton" && $0.label == "Add a stop between Amarillo and Santa Fe" }, "a higher limit in Settings hides the warnings")
    case "catchup":
        k.check(k.says("Did you make it to First?") && k.says("Then 3 more stops to ask about"), "four have passed: it asks about the oldest", "\(k.texts())"); k.shot("ask")
        k.press("Yes"); k.spin(0.6); k.check(s.data.places.count == 1 && s.data.places[0].arrival == today.adding(-8) && s.data.places[0].departure == today.adding(-6) && s.data.markedStates.contains("KS"), "Yes puts it on the map on its own days")
        k.check(k.says("Did you make it to Second?") && k.says("Then 2 more stops"), "and asks about the next"); k.press("Skipped It"); k.spin(0.6); k.check(trip().maybe.map(\.name) == ["Second"] && !s.data.markedStates.contains("OK"), "Skipped It moves it to Maybe")
        k.check(k.says("Did you make it to Third?") && p.due?.day.arrival == today.adding(-3), "the one after keeps its own day", "\(String(describing: p.due?.day.arrival))"); k.press("Yes"); k.spin(0.6); k.check(k.says("What are you doing at Third?", in: k.window.attachedSheet) && s.data.places.count == 1, "with no visit type yet, it asks that first"); k.shot("type")
        k.press("Boondocked", in: k.window.attachedSheet ?? k.window); k.spin(0.8); k.check(s.data.places.last?.arrival == today.adding(-3) && s.data.places.last?.typeID == s.data.types[3].id, "then puts it on the map"); k.check(k.says("Did you make it to Fourth?") && !k.says("to ask about"), "the last one")
        k.press("Not Yet"); k.spin(0.6); k.check(!k.says("Did you make it") && trip().stops.contains { $0.name == "Fourth" && !$0.isMade }, "Not Yet leaves it alone for today"); do { let id = trip().stops.first { !$0.isMade }!.id, u = UserDefaults(suiteName: "notyet-check")!; func asks(_ day: CalendarDay?) -> Bool { u.set(day.map { [id.uuidString: $0.text] }, forKey: "notYet"); return TripPlanner(store: s, drives: k.drives, settings: u).due?.day.id == id }
            k.check(!asks(today) && asks(today.adding(-1)) && asks(nil), "Not Yet lasts through today and it asks again tomorrow"); u.removePersistentDomain(forName: "notyet-check") }; s.history.undo(); k.spin(0.4); k.check(k.says("Did you make it to Third?"), "Undo takes back the last answer"); s.history.undo(); s.history.undo(); k.spin(0.4); k.check(s.data.places.isEmpty && names().count == 5, "and the ones before it", "\(names())")
        k.press("Visited", role: nil); k.spin(1); k.check(k.says("Did you make it to First?"), "it asks on the Visited side too")
    case "here":
        row("Chaco Culture"); k.press("I'm Here Now"); k.spin(0.6); k.check(names()[3] == "Chaco Culture" && trip().madeCount == 4 && s.data.places.last?.arrival == today, "I'm Here Now makes it the current stop", "\(names())"); k.check(s.data.places.first { $0.name == "Amarillo" }?.departure == today, "and ends the stay before it"); k.check(k.says("Chaco Culture is on your map now."), "and says so")
        s.history.undo(); k.spin(0.4); k.check(trip().madeCount == 3 && names()[4] == "Chaco Culture", "Undo takes it all back")
        row("Las Vegas"); k.press("I'm Here Now"); k.spin(0.5); k.check(k.says("What are you doing at Las Vegas?", in: k.window.attachedSheet), "without a visit type it asks"); k.press("Cancel", in: k.window.attachedSheet ?? k.window); k.spin(0.8); k.check(k.window.attachedSheet == nil && trip().madeCount == 3, "Cancel leaves it planned")
        k.press("I'm Here Now"); k.spin(0.5); let asked = k.says("What are you doing at Las Vegas?", in: k.window.attachedSheet); let vegas = trip().stops.first { $0.name == "Las Vegas" }!; s.update("Remove Stop") { $0.removeStop(vegas.id, from: trip().id) }; k.spin(1); k.check(asked && k.window.attachedSheet == nil && p.arriving == nil, "the question goes away if its stop does"); s.history.undo(); p.cancelArriving(); k.spin(0.4); k.check(names().contains("Las Vegas"), "Undo brings the stop back")
        row("White Sands"); k.check(k.says("Add to Trip") && !k.says("I'm Here Now"), "a maybe can be added to the trip"); k.press("Add to Trip"); k.spin(0.4); k.check(names().last == "White Sands" && trip().maybe.isEmpty, "and goes at the end"); k.press("Remove"); k.spin(0.4); k.check(!names().contains("White Sands") && k.says("Removed White Sands."), "Remove takes it out and says so")
    case "leave":
        k.click(975, 275); k.spin(1.2); typeIn("Optional", "Unfinished"); k.check(p.draftHasChanges, "a new stop with a typed name"); row("Santa Fe"); k.spin(0.8); k.check(k.window.attachedSheet != nil, "picking another stop asks about it first"); if let a = k.window.attachedSheet { k.shot("ask", a); k.press("Keep Editing", in: a) }; k.spin(0.8); k.check(p.draft?.name == "Unfinished", "Keep Editing keeps it")
        row("Santa Fe"); k.spin(0.8); if let a = k.window.attachedSheet { k.press("Add Stop", in: a) }; k.spin(0.8); k.check(names().last == "Unfinished" && p.selection == trip().stops[3].id, "Add Stop adds it and goes on", "\(names())")
        k.press("Done"); k.click(975, 275); k.spin(1); typeIn("Optional", "Second try"); k.press("Visited", role: nil); k.spin(1); k.check(k.window.title == "Campadre" && p.draft?.name == "Second try", "going to Visited keeps an unfinished stop"); k.press("Trips", role: nil); k.spin(1.5); k.check(k.says("Second try") || p.draft?.name == "Second try", "and it's still there after"); k.press("Cancel"); k.spin(0.4)
        p.deleting = trip(); k.spin(0.8); if let a = k.window.attachedSheet { k.shot("delete", a); k.press("Delete Trip", in: a) }; k.spin(1); k.check(s.data.trips.isEmpty && s.data.places.count == 6 && k.says("Plan a trip"), "deleting a trip keeps its pins"); k.check(k.says("Deleted “Desert loop”."), "and says so"); k.press("Undo"); k.spin(0.8); k.check(s.data.trips.count == 1 && k.says("Desert loop"), "Undo brings it back")
        p.newTrip(); k.spin(0.8); if let f = k.window.attachedSheet { k.press("Create Trip", in: f) }; k.spin(0.8); k.check(s.data.trips.count == 2 && p.trip?.stops.isEmpty == true, "a second trip can be made"); p.show(s.data.trips[0].id); k.spin(0.5); k.check(k.window.title == "Desert loop", "and switched back from")
    case "gone":
        k.click(975, 275); k.spin(1.2); typeIn("Optional", "Unfinished"); k.check(p.draftHasChanges && k.says("Add Stop"), "a new stop with a typed name")
        s.update("Clear Map") { $0.clearTravels() }; k.spin(0.8); k.check(p.draft == nil && !p.draftHasChanges && !k.says("Add Stop") && k.says("Plan a trip"), "clearing the map takes the unfinished stop's panel away"); k.shot("cleared")
        let map = k.views().compactMap { $0 as? MKMapView }.first; print("   map", map.map { "\($0.region.center)" } ?? "none")
        k.type("Moab, UT"); k.wait(8) { k.says("Moab") }; k.spin(1.5); k.searchBox()?.currentEditor()?.insertNewline(nil); k.wait(8) { map.map { abs($0.region.center.latitude - 38.57) < 0.5 && $0.region.span.latitudeDelta < 4 } ?? false }; k.spin(1)
        k.check(map.map { abs($0.region.center.latitude - 38.57) < 0.5 && abs($0.region.center.longitude + 109.55) < 0.5 } ?? false && p.draft == nil, "with no trip, search shows the place on the map", map.map { "\($0.region)" } ?? "no map"); k.shot("shown")
        s.history.undo(); k.spin(0.8); k.check(p.trip?.name == "Desert loop" && p.draft?.name == "Unfinished", "Undo brings back the trip and the unfinished stop"); k.press("Add Stop"); k.spin(0.6); k.check(names().last == "Unfinished", "which can still be added", "\(names())")
    case "offline":
        k.wait(3) { k.says("Drive time needs internet") }; k.check(k.says("Drive time needs internet") && k.window.subtitle == "8 stops", "without internet it says so", k.window.subtitle); row("Santa Fe"); k.press("One more night at Santa Fe"); k.check(trip().stops[3].nights == 3, "and the plan can still be changed"); k.shot("offline")
        let began = Date.now; net.online = true; k.wait(45) { k.drives.drive(from: trip().stops[6], to: trip().stops[7]) != nil }; k.spin(0.5); print("   back after", Int(Date.now.timeIntervalSince(began)), "s"); k.check(k.says("hr drive") && k.window.subtitle.contains("miles"), "drives fill in once it's back", k.window.subtitle)
        net.online = false; let again = DriveTimes(folder: URL(filePath: k.out).appending(path: "map")) { _, _ in throw URLError(.notConnectedToInternet) }; k.check(again.drive(from: trip().stops[3], to: trip().stops[4]) != nil, "and are still there the next time, offline")
    case "files":
        s.finishForGood(); k.spin(0.5); let home = URL(filePath: k.out).appending(path: "map"); let again = TravelStore(folder: home, photos: PhotoFiles(folder: home.appending(path: "Photos")) { _ in }); k.check(again.data == s.data && again.data.trips[0].stops.count == 8, "a trip is saved and reads back the same")
        s.update("Clear") { $0.clearTravels() }; k.spin(0.8); k.check(s.data.trips.isEmpty && k.says("Plan a trip"), "clearing the map clears trips"); s.history.undo(); k.spin(0.5); k.check(s.data.trips.count == 1, "and Undo brings them back"); k.check(!k.files.isMapEmpty, "a map with trips isn't empty")
    default: k.check(false, "no part \(part)")
    }
    k.finish()
} }

@MainActor final class FakeDrop: NSObject, @preconcurrency NSDraggingInfo {
    static var items: [NSDraggingItem] = [], view: NSView?
    let draggingPasteboard: NSPasteboard, table: NSTableView
    init(_ b: NSPasteboard, _ t: NSTableView) { draggingPasteboard = b; table = t }
    var draggingDestinationWindow: NSWindow? { table.window }
    var draggingSourceOperationMask: NSDragOperation { [.move, .generic, .copy] }
    var draggingLocation: NSPoint { .zero }; var draggedImageLocation: NSPoint { .zero }; var draggedImage: NSImage? { nil }
    var draggingSource: Any? { table }; static var count = 7; let draggingSequenceNumber: Int = { FakeDrop.count += 1; return FakeDrop.count }()
    func slideDraggedImage(to screenPoint: NSPoint) {}
    var draggingFormation: NSDraggingFormation = .default; var animatesToDestination = false; var numberOfValidItemsForDrop = 1
    func enumerateDraggingItems(options: NSDraggingItemEnumerationOptions, for view: NSView?, classes: [AnyClass], searchOptions: [NSPasteboard.ReadingOptionKey: Any], using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {}
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }; func resetSpringLoading() {}
}
extension NSTableView {
    func draggingSourceOperationMaskForCheck(_ row: Int, _ info: FakeDrop) {
        let s = NSSelectorFromString("tableView:draggingSession:willBeginAtPoint:forRowIndexes:"); print("   source has willBegin:", (dataSource as AnyObject).responds(to: s))
    }
}
