import AppKit
import SwiftUI
import MapKit
@main struct Main { @MainActor static func main() {
    let part = CommandLine.arguments[3], t = CalendarDay.today
    for key in ["openTrip", "notYet"] { UserDefaults.standard.removeObject(forKey: key) }; UserDefaults.standard.set("trips", forKey: "mode")
    let k = Kit(find: { a, b in let m = MKMapPoint(a).distance(to: MKMapPoint(b)); return Drive(seconds: m / 18, meters: m, line: [[a.latitude, a.longitude], [b.latitude, b.longitude]]) }), p = k.planner, s = k.store
    k.fill(); let ty = s.data.types[1].id, NM = StateAtlas.shared["NM"]!
    func st(_ n: String, _ nights: Int, _ lat: Double = 35, booked: CalendarDay? = nil, type: UUID?) -> Stop { Stop(stateCode: "NM", name: n, latitude: lat, longitude: -106, typeID: type, nights: nights, booked: booked) }
    func st(_ n: String, _ nights: Int, _ lat: Double = 35, booked: CalendarDay? = nil) -> Stop { st(n, nights, lat, booked: booked, type: ty) }
    func pin(_ n: String) -> Place? { s.data.places.first { $0.name == n } }
    func dates(_ n: String) -> String { pin(n).map { "\($0.arrival.map { "\(t.days(until: $0))" } ?? "-")…\($0.departure.map { "\(t.days(until: $0))" } ?? "-")" } ?? "no pin" }
    func show() { k.window.orderBack(nil); k.spin(1.5) }
    func names(_ i: Int = 0) -> [String] { s.data.trips[i].stops.map(\.name) }
    /// Answers Not Yet, as if on an earlier day.
    func saidNotYet(_ stop: Stop, daysAgo: Int) { UserDefaults.standard.set([stop.id.uuidString: t.adding(-daysAgo).text], forKey: "notYet") }
    switch part {
    case "yesnotes":
        s.update { $0.trips = [Trip(name: "T", start: t.adding(-2), end: t.adding(9), stops: [st("A", 4), st("B", 2, 36, booked: t)])] }
        p.arrive(at: p.trip!.stops[0], in: p.trip!.id); UserDefaults.standard.set("visited", forKey: "mode"); show()
        k.open("New Mexico"); let a = pin("A")!; k.pin.edit(a); k.spin(0.8); k.pin.place!.notes = "A long note"; k.spin(0.5)
        k.press("Yes"); k.spin(1)
        k.check(k.pin.place?.notes == "A long note", "the open pin keeps what was typed", k.pin.place?.notes ?? "closed")
        k.check(k.pin.place?.departure == t, "and shows the new leaving day", k.pin.place?.departure?.text ?? "-"); k.shot("open")
        k.check(k.press("Save"), "it can still be saved"); k.spin(0.8)
        k.check(pin("A")?.notes == "A long note" && dates("A") == "-2…0" && dates("B") == "0…2", "both are right on the map", "\(dates("A")) \(dates("B"))")
    case "late":
        s.update { $0.trips = [Trip(name: "T", start: t.adding(-5), end: t.adding(9), stops: [st("A", 3), st("B", 2, 36, booked: t.adding(-2)), st("C", 2, 37)])] }
        p.arrive(at: p.trip!.stops[0], in: p.trip!.id); p.arrive(at: p.trip!.stops[2], in: p.trip!.id, on: t); show()
        k.press("Yes"); k.spin(0.8)
        k.check(names() == ["A", "B", "C"], "a stop confirmed late goes where its day is", "\(names())")
        k.check(p.plan!.days.map(\.missed) == [0, 0, 0], "no nights are missed", "\(p.plan!.days.map(\.missed))"); k.shot("list")
    case "whichday":
        s.update { $0.trips = [Trip(name: "T", start: t.adding(-3), end: t.adding(9), stops: [st("A", 3, type: nil), st("B", 2, 36)])] }
        saidNotYet(p.trip!.stops[0], daysAgo: 1); show()
        // The planner reads it as it opens, so this one has to be told.
        let q = TripPlanner(store: s, drives: k.drives); k.window.contentView = NSHostingView(rootView: ContentView().environment(s).environment(k.pin).environment(q).environment(k.main).frame(minWidth: 960, minHeight: 600).followsTheme()); k.spin(1.5)
        k.press("Yes"); k.spin(1); let sheet = k.window.sheets.first
        k.check(sheet.map { k.says("What day did you get to A?", in: $0) } == true, "asks which day it was", sheet.map { "\(k.texts($0))" } ?? "no question")
        if let sheet { k.shot("day", sheet); print(k.elements(sheet).filter { $0.role == "AXButton" }.map(\.label))
            let rows = k.elements(sheet).filter { $0.role == "AXButton" }.map(\.label); k.check(rows.first?.hasPrefix("Today, ") == true && rows.dropFirst().first?.hasPrefix("Yesterday, ") == true && rows.count == 3, "today or yesterday, and nothing before the last Not Yet", "\(rows)")
            k.press(rows.first ?? "", in: sheet); k.spin(1); k.check(k.window.sheets.first.map { k.says("What are you doing at A?", in: $0) } == true, "then asks what they're doing there", "\(k.window.sheets.map { k.texts($0) })")
            if let next = k.window.sheets.first { k.shot("type", next); k.press("Dry Camped", in: next); k.spin(1) } }
        k.check(k.window.sheets.isEmpty && dates("A") == "0…3", "the pin has the day they chose", dates("A"))
    case "plainyes":
        s.update { $0.trips = [Trip(name: "T", start: t.adding(-3), end: t.adding(9), stops: [st("A", 3), st("B", 2, 36)])] }; show()
        k.press("Yes"); k.spin(0.8); k.check(k.window.sheets.isEmpty && dates("A") == "-3…0", "with no Not Yet before, the planned day is right and nothing is asked", dates("A"))
        k.press("Not Yet"); k.spin(0.5); k.check(p.due == nil, "Not Yet puts it off", p.due?.day.stop.name ?? ""); k.check(UserDefaults.standard.dictionary(forKey: "notYet")?.count == 1, "and is remembered", "\(UserDefaults.standard.object(forKey: "notYet") ?? "nothing")")
        p.arrive(at: p.trip!.stops[1], in: p.trip!.id, on: t); k.check(dates("B") == "0…2", "I'm Here Now is today", dates("B"))
    case "twotrips":
        s.update { $0.trips = [Trip(name: "Old", start: t.adding(-30), end: t.adding(-20), stops: [st("Old stop", 2)]), Trip(name: "Now", start: t, end: t.adding(9), stops: [st("New stop", 2)])] }; show()
        k.press("Not Yet"); k.spin(0.5); k.check(p.due?.day.stop.name == "Old stop", "asks about the other trip's stop next", p.due?.day.stop.name ?? "nothing"); if p.due != nil { k.press("Not Yet"); k.spin(0.5) }
        k.check(p.due == nil && !k.says("Did you make it"), "then stops asking for today", p.due?.day.stop.name ?? "")
        k.check(TripPlanner(store: s, drives: k.drives).due == nil, "also after reopening the app")
    case "wrongtrip":
        s.update { $0.trips = [Trip(name: "First", start: t.adding(20), end: t.adding(30), stops: [st("A", 2)])] }; show()
        p.place(); p.put(at: .init(latitude: 36, longitude: -106), in: NM, name: "Typed"); p.draft?.notes = "typed"; k.spin(0.8)
        p.newTrip(); k.spin(1); k.press("Create Trip", in: k.window.sheets.first!); k.spin(2)
        k.check(p.trip?.name == "First", "the stop's own trip stays open while it's being added", p.trip?.name ?? "-"); k.shot("asking")
        if let w = k.window.sheets.first ?? k.others().first { k.press("Add Stop", in: w); k.spin(1.5) } else { k.check(false, "asks about the unfinished stop") }
        k.check(names(0) == ["A", "Typed"] && names(1).isEmpty, "it goes into the trip it was started in", "\(names(0)) \(names(1))"); k.check(p.trip?.id == s.data.trips[1].id && p.draft == nil, "then the new trip opens", p.trip?.name ?? "-")
    case "redate":
        k.fillTrip(); show(); let id = p.trip!.stops[2].placeID!; k.pin.edit(s.data.places.first { $0.id == id }!); k.pin.place!.arrival = t.adding(-9); k.pin.place!.departure = t.adding(-7); k.pin.save(); k.spin(0.6)
        k.check(names().prefix(3) == ["Amarillo", "Bennett Spring State Park", "Devil's Den State Park"], "new dates on a pin put its stop in order", "\(names().prefix(3))")
        k.check(p.plan!.days[3].arrival == t.adding(-1) || p.plan!.days[3].arrival == t, "the next stop follows the last one made", p.plan!.days[3].arrival.text); k.shot("list")
    case "gonetype":
        s.update { d in d.trips = [Trip(name: "T", start: t.adding(-3), end: t.adding(9), stops: [])]; d.types.append(StayType(name: "Extra", colorHex: "0E7490")) }; let extra = s.data.types.last!.id; show()
        p.place(); p.put(at: .init(latitude: 40.8, longitude: -99.7), in: StateAtlas.shared["NE"]!, name: "Kearney"); p.draft?.typeID = extra; k.spin(0.6)
        s.update("Delete Visit Type") { $0.deleteType(extra, movingTo: nil) }; k.spin(0.5); k.check(p.draft?.typeID == nil, "the unfinished stop lets go of it")
        s.history.undo(); k.check(p.draft?.typeID == extra, "and has it again after Undo"); s.history.redo(); k.press("Add Stop"); k.spin(0.8)
        k.check(p.trip!.stops[0].typeID == nil, "it's saved with none chosen"); k.press("Yes"); k.spin(1)
        k.check(k.window.sheets.first.map { k.says("What are you doing at Kearney?", in: $0) } == true, "on arriving it asks what they're doing there")
    case "pastgonetype":
        s.update { d in d.trips = [Trip(name: "T", start: t.adding(-3), end: t.adding(9), stops: [])]; d.types.append(StayType(name: "Extra", colorHex: "0E7490")) }; let extra = s.data.types.last!.id; show()
        p.place(before: nil, between: nil, past: .init(arrival: t.adding(-3), nights: 2)); p.put(at: .init(latitude: 40.8, longitude: -99.7), in: StateAtlas.shared["NE"]!, name: "Kearney"); p.draft?.typeID = extra
        k.check(p.canSaveDraft, "it can be added with a type"); s.update { $0.deleteType(extra, movingTo: nil) }; k.check(!p.canSaveDraft, "but not once that's gone"); p.saveDraft(); k.check(pin("Kearney") == nil, "so no gray pin")
    case "skip":
        k.fillTrip(); show(); let sf = p.trip!.stops[3]; p.place(before: sf.id, between: nil); p.put(at: .init(latitude: 36, longitude: -104), in: NM, name: "New"); k.spin(0.5)
        p.setAside(sf, in: p.trip!.id); k.spin(0.4); k.press("Add Stop"); k.spin(0.6); let after = names(); k.check(after[3] == "New" && after[4] == "Chaco Culture", "keeps its place when the next stop is skipped", "\(after)")
        // The next one can also be reached early, or come back with Undo.
        let chaco = p.trip!.stops[4]; p.place(before: chaco.id, between: nil); p.put(at: .init(latitude: 36, longitude: -105), in: NM, name: "Second"); p.remove(chaco); s.history.undo(); p.saveDraft(); k.check(Array(names()[3...5]) == ["New", "Second", "Chaco Culture"], "and when that is undone", "\(names())")
        let c2 = p.trip!.stops[5]; p.place(before: c2.id, between: nil); p.put(at: .init(latitude: 36, longitude: -105.5), in: NM, name: "Third"); p.arrive(at: c2, in: p.trip!.id, on: t); p.saveDraft(); k.check(names()[3] == "Chaco Culture" && Array(names()[4...6]) == ["New", "Second", "Third"], "and when the next one is reached early", "\(names())")
        let last = p.trip!.stops.last!; p.place(before: last.id, between: nil); p.put(at: .init(latitude: 36, longitude: -106.5), in: NM, name: "Fourth"); p.remove(last); p.saveDraft(); k.check(names().last == "Fourth", "at the end when nothing follows", "\(names())")
        p.place(after: names().firstIndex(of: "New").map { p.trip!.stops[$0].id }); p.put(at: .init(latitude: 36.2, longitude: -106.5), in: NM, name: "Fifth"); let five = p.trip!.stops.firstIndex { $0.name == "Second" }!; p.draftAnchor = p.trip!.stops[five].id; p.saveDraft(); k.check(names().firstIndex(of: "Fifth") == names().firstIndex(of: "Second")! + 1, "Comes after still works", "\(names())")
    case "sameday":
        s.update { $0.trips = [Trip(name: "T", start: t, end: t.adding(9), stops: [st("A", 3), st("B", 2, 36), st("C", 1, 37)])] }; p.arrive(at: p.trip!.stops[0], in: p.trip!.id); p.arrive(at: p.trip!.stops[1], in: p.trip!.id, on: t); show()
        k.check(p.plan!.days[0].stop.nights == 0 && p.plan!.days.filter { $0.isTonight(t) }.map(\.stop.name) == ["B"], "only one stop is tonight's", "\(p.plan!.days.map { $0.text })"); k.shot("list")
    default: k.check(false, "there is a part called \(k.part)") }
    k.finish()
} }
