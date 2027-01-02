import AppKit
import SwiftUI
import MapKit
@main struct Main { @MainActor static func main() {
    let k = Kit(); let store = k.store, pin = k.pin, window = k.window, atlas = StateAtlas.shared
    if k.part != "start" { k.fill() }
    window.orderBack(nil); k.spin(2); k.warmUp()
    func header(_ name: String) -> Bool { window.title == name }
    switch k.part {
    case "open1", "open2", "open3", "open4":
        // Every state opens with a click on it, and on its side label if it has one.
        let l = k.usLayout(), n = Int(k.part.suffix(1))! - 1; var wrong: [String] = []
        for (i, s) in atlas.states.enumerated() where i % 4 == n {
            let p = k.chipPoint(s.code, l) ?? k.usPoint(s.code, l)
            k.click(p.x, p.y); k.wait(3) { window.title != "Campadre" }
            if window.title != s.name { wrong.append("\(s.code)->\(window.title)") }
            k.back()
        }
        k.check(wrong.isEmpty, "every fourth state opens with a click, starting at \(n + 1)", "\(wrong)")
    case "start":
        k.check(k.says("Click a state you've been to"), "empty map shows how to begin")
        let l = k.usLayout(), p = k.usPoint("CO", l); k.click(p.x, p.y); k.wait(4) { header("Colorado") }; k.spin(2)
        k.check(header("Colorado"), "clicking Colorado opens it", window.title)
        k.check(k.says("What have you done in Colorado?"), "asks what was done there")
        k.press("Camped", role: "AXCheckBox"); k.check(store.data.marks(in: "CO").count == 1, "checking Camped marks it")
        k.back(); k.spin(0.6)
        k.check(!k.says("Click a state you've been to") , "the steps go away once a state is marked"); k.shot("after-first")
        store.history.undo(); k.spin(0.5); k.check(k.says("Click a state you've been to"), "and return if it is undone")
    case "hover":
        let l = k.usLayout(), p = k.usPoint("MO", l); k.hover(p.x, p.y); k.shot("hover")
        let h = atlas["HI"]!.mapPath.boundingRect; k.click(l.x + (h.midX + h.width * 0.2) * l.scale, l.y + (h.minY + h.height * 0.1) * l.scale); k.wait(3) { header("Hawaii") }; k.check(header("Hawaii"), "the HI label opens Hawaii", window.title); k.back()
        // Keys: arrows and Return, right after coming back from a state.
        k.spin(0.5); for _ in 0 ..< 2 { k.key(124, "\u{F703}", [.function, .numericPad]); k.spin(0.2) }; k.key(36, "\r"); k.wait(3) { window.title != "Campadre" }
        print("responder", String(describing: window.firstResponder).prefix(90)); k.shot("keys")
        k.check(header("Missouri"), "arrow right from Kansas and Return opens Missouri", window.title)
    case "newpin":
        k.open("Missouri"); let count = store.data.places.count
        k.click(620, 420); k.wait(2) { pin.place != nil }; k.spin(1)
        k.check(pin.isNew && pin.isMissingType, "a click starts a new pin with no type chosen")
        k.check(k.element("Add Place", role: "AXButton")?.enabled == false, "Add Place waits for a type")
        k.check(k.says("Choose what you did here"), "and says why")
        let was = pin.place!.coordinate; k.click(560, 470); k.spin(0.6)
        k.check(pin.place!.coordinate.latitude != was.latitude, "a second click moves the new pin")
        let before = pin.place!.coordinate; if let e = k.elements().first(where: { $0.label.hasPrefix("New") || $0.label.contains("pin") }) { print("pin element", e.role, e.label) }
        k.drag(from: CGPoint(x: 560, y: 440), to: CGPoint(x: 640, y: 400)); k.spin(0.6); k.shot("dragged")
        k.check(pin.place!.coordinate.longitude > before.longitude + 0.2, "dragging the new pin moves it", "\(before) \(pin.place!.coordinate)")
        k.press("Boondocked", role: "AXRadioButton"); k.check(!pin.isMissingType, "choosing a type"); k.shot("typed")
        k.press("Add Place"); k.spin(0.6); k.check(store.data.places.count == count + 1 && pin.place == nil, "Add Place saves it")
        store.history.undo(); k.check(store.data.places.count == count, "Undo takes it out again"); store.history.redo(); k.check(store.data.places.count == count + 1, "Redo puts it back")
    case "savedpin":
        k.open("Missouri"); let id = store.data.places[2].id; func now() -> Place { store.data.places.first { $0.id == id }! }; let start = now()
        // Ozark riverways: its pin is at about 721,517 in the 1240-point window.
        k.click(721, 513); k.wait(2) { pin.place != nil }; k.spin(0.8); k.check(pin.place?.id == id, "clicking a pin opens it", "\(String(describing: pin.place?.name))")
        k.click(560, 330); k.spin(0.8); k.check(pin.place == nil && now() == start, "clicking elsewhere closes it and nothing moved")
        k.click(721, 513); k.wait(2) { pin.place != nil }; k.spin(0.8); k.press("Move Pin"); k.check(k.says("Click where the pin should go."), "Move Pin says what to do"); k.shot("moving")
        k.click(560, 330); k.spin(0.8); k.check(pin.place?.id == id && pin.place!.latitude != start.latitude, "then a click moves it"); k.check(!k.says("Click where the pin should go."), "and the message goes away")
        store.history.undo(); k.spin(0.3); k.check(pin.place?.latitude == start.latitude, "Undo moves it back")
        k.drag(from: CGPoint(x: 721, y: 510), to: CGPoint(x: 640, y: 560)); k.spin(0.6); k.shot("dragged"); k.check(pin.place!.longitude < start.longitude - 0.3 && pin.place!.latitude < start.latitude - 0.1, "dragging moves it", "\(start.coordinate) \(pin.place!.coordinate)")
        let dropped = pin.place!.coordinate; k.press("Save"); k.spin(0.5); k.check(now().coordinate.latitude == dropped.latitude, "Save keeps the new spot")
        let centre = k.elements().count; _ = centre
        // Dragging the map itself still pans it and moves no pin.
        let all = store.data; k.drag(from: CGPoint(x: 500, y: 300), to: CGPoint(x: 600, y: 360)); k.spin(0.8); k.shot("panned"); k.check(store.data == all && pin.place == nil, "dragging the map only pans it")
    case "delete":
        k.open("Missouri"); let all = store.data; pin.edit(store.data.places[2]); k.spin(1.2); k.press("Delete…"); k.spin(0.8); k.shot("ask")
        if let sheet = window.attachedSheet ?? k.others().first { k.shot("ask-sheet", sheet); print(k.texts(sheet)); k.press("Delete", in: sheet) } else { print("no sheet") }
        k.spin(1); k.check(store.data.places.count == 2, "Delete removes it"); k.check(k.says("Deleted “Ozark riverways”."), "a message says so"); k.shot("deleted")
        k.press("Undo"); k.spin(0.6); k.check(store.data == all, "its Undo button brings it back"); k.check(!k.says("Deleted “Ozark"), "and the message goes")
    case "dates":
        k.open("Missouri"); pin.edit(store.data.places[1]); k.spin(1.2); k.check(!k.says("Left"), "no Left before Arrived")
        k.press("Arrived: not set"); k.spin(0.8); guard let pop = k.others().first else { k.check(false, "a calendar opens"); break }
        k.shot("calendar", pop); k.press("Done", in: pop); k.spin(0.8); k.check(pin.place?.arrival == .today, "Done sets the day shown", "\(String(describing: pin.place?.arrival))"); k.check(k.says("Left"), "then Left appears"); k.shot("one-date")
        pin.place?.arrival = CalendarDay(year: 2024, month: 7, day: 4); k.spin(0.3); k.press(k.elements().first { $0.label.hasPrefix("Left:") && $0.role == "AXButton" }?.label ?? "Left: not set"); k.spin(0.8)
        if let p = k.others().first { k.shot("left", p); k.press("Done", in: p); k.spin(0.6); k.check(pin.place?.departure == CalendarDay(year: 2024, month: 7, day: 4), "Left opens on the arrival day", "\(String(describing: pin.place?.departure))") } else { k.check(false, "Left opens a calendar") }
        k.press(k.elements().first { $0.label.hasPrefix("Arrived:") && $0.role == "AXButton" }!.label); k.spin(0.8)
        if let p = k.others().first { k.press("Clear", in: p); k.spin(0.6) }; k.check(pin.place?.arrival == nil && pin.place?.departure == nil, "Clear removes both")
    default: k.check(false, "there is a part called \(k.part)")
    }
    k.finish()
} }
