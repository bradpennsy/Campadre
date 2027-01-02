import AppKit
import SwiftUI
import MapKit
import UniformTypeIdentifiers
// Drives the complete app through its own menu bar, invisibly, on made-up travels.
@MainActor enum WholeApp {
    static var failures = 0, clicks = 10
    static var planner: TripPlanner!
    static func start(_ store: TravelStore, _ pin: PinDraft) {
        setvbuf(stdout, nil, _IONBF, 0)
        let yes: @convention(block) (AnyObject) -> Bool = { _ in true }
        method_setImplementation(class_getInstanceMethod(NSApplication.self, NSSelectorFromString("isActive"))!, imp_implementationWithBlock(yes))
        NotificationCenter.default.addObserver(forName: NSWindow.didUpdateNotification, object: nil, queue: nil) { n in nonisolated(unsafe) let o = n.object; MainActor.assumeIsolated { let w = o as? NSWindow; w?.alphaValue = 0; w?.ignoresMouseEvents = true } }
        Task { @MainActor in
            await wait(1.2)
            _ = NSApp.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: NSNumber(value: true), with: "AXEnhancedUserInterface")
            if main == nil { print("no main window at first"); EnvironmentValues().openWindow(id: "main"); await wait(1) }
            guard let main else { print("FAIL no window"); _exit(1) }
            main.makeKey(); await wait(1)
            await run(UserDefaults.standard.string(forKey: "Part") ?? "", store, pin, main)
            print(failures == 0 ? "ALL OK" : "\(failures) FAILED"); fflush(stdout); _exit(0)
        }
    }
    static var main: NSWindow? { NSApp.windows.first { $0.identifier?.rawValue.hasPrefix("main") ?? false } }
    static func wait(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
    static func check(_ ok: Bool, _ what: String, _ d: @autoclosure () -> String = "") { if ok { print("ok  ", what) } else { failures += 1; print("FAIL", what, "|", d()) } }
    static func all(_ v: NSView) -> [NSView] { [v] + v.subviews.flatMap(all) }

    static func item(_ menu: String, _ start: String) -> (NSMenu, Int)? {
        guard let m = NSApp.mainMenu?.items.first(where: { $0.title == menu })?.submenu else { return nil }
        m.delegate?.menuNeedsUpdate?(m); m.update(); guard let i = m.items.firstIndex(where: { $0.title.hasPrefix(start) }) else { return nil }
        return (m, i)
    }
    static func title(_ menu: String, _ start: String) -> String { item(menu, start).map { $0.0.items[$0.1].title } ?? "none" }
    static func on(_ menu: String, _ start: String) -> Bool { item(menu, start).map { $0.0.items[$0.1].isEnabled } ?? false }
    static func choose(_ menu: String, _ start: String) async { if let (m, i) = item(menu, start) { m.performActionForItem(at: i) } else { check(false, "\(menu) has \(start)") }; await wait(0.5) }
    /// Presses a keyboard shortcut the way the app would receive it.
    static func press(_ key: String, _ mods: NSEvent.ModifierFlags, code: UInt16 = 0) async {
        // Built like a keyboard's, and sent only to this app.
        let codes: [String: CGKeyCode] = ["z": 6, "f": 3, "+": 24, "=": 24, "-": 27, "[": 33, "tab": 48, "1": 18, "2": 19, "n": 45, "down": 125, "up": 126, "return": 36]
        let e = CGEvent(keyboardEventSource: nil, virtualKey: codes[key]!, keyDown: true)!; e.flags = CGEventFlags(rawValue: UInt64(mods.rawValue)).union(key == "+" ? .maskShift : ["down", "up"].contains(key) ? [.maskNumericPad, .maskSecondaryFn] : [])
        NSApp.postEvent(NSEvent(cgEvent: e)!, atStart: false); await wait(0.5)
    }
    static func search(_ w: NSWindow) -> NSTextField? { all(w.contentView!.superview!).compactMap { $0 as? NSTextField }.first { ($0.placeholderString ?? $0.placeholderAttributedString?.string ?? "").hasPrefix("Search") } }
    static func open(_ name: String, _ w: NSWindow) async { let f = search(w)!; w.makeFirstResponder(f); f.currentEditor()?.insertText(name); await wait(0.8); f.currentEditor()?.insertNewline(nil); for _ in 0..<40 where w.title != name { await wait(0.1) }; await wait(1.5) }
    static func strings(_ w: NSWindow) -> [String] {
        var out: [String] = [], seen = Set<ObjectIdentifier>()
        func raw(_ e: AnyObject, _ k: String) -> Any? { e.responds(to: NSSelectorFromString(k)) ? (e as? NSObject)?.value(forKey: k) : nil }
        func walk(_ e: AnyObject, _ d: Int) { guard d < 60, seen.insert(ObjectIdentifier(e)).inserted else { return }
            for k in ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"] { if let s = raw(e, k) as? String, !s.isEmpty { out.append(s) } }
            for c in raw(e, "accessibilityChildren") as? [AnyObject] ?? [] { walk(c, d + 1) } }
        walk(w.contentView!, 0); for v in all(w.contentView!) { walk(v, 0) }; return out
    }
    /// Any control VoiceOver could press, by its name.
    static func control(_ name: String, _ w: NSWindow) -> NSObject? {
        var found: NSObject?, seen = Set<ObjectIdentifier>()
        func raw(_ e: AnyObject, _ k: String) -> Any? { e.responds(to: NSSelectorFromString(k)) ? (e as? NSObject)?.value(forKey: k) : nil }
        func walk(_ e: AnyObject, _ d: Int) { guard found == nil, d < 60, seen.insert(ObjectIdentifier(e)).inserted else { return }
            if ["AXButton", "AXLink"].contains(raw(e, "accessibilityRole") as? String ?? ""), ["accessibilityLabel", "accessibilityTitle"].contains(where: { raw(e, $0) as? String == name }) { found = e as? NSObject; return }
            for c in raw(e, "accessibilityChildren") as? [AnyObject] ?? [] { walk(c, d + 1) } }
        walk(w.contentView!, 0); for v in all(w.contentView!) { walk(v, 0) }; return found
    }
    static func usable(_ name: String, _ w: NSWindow) -> Bool? { control(name, w)?.value(forKey: "isAccessibilityEnabled") as? Bool }
    static func push(_ name: String, _ w: NSWindow) { guard let c = control(name, w) else { check(false, "there is a “\(name)”", "\(strings(w))"); return }; _ = c.perform(NSSelectorFromString("accessibilityPerformPress")) }
    static func buttons(_ w: NSWindow) -> [NSButton] { all(w.contentView!.superview!).compactMap { $0 as? NSButton }.filter { !$0.title.isEmpty && !$0.isHidden } }

    static func run(_ part: String, _ store: TravelStore, _ pin: PinDraft, _ w: NSWindow) async {
        func fill() { store.update("Setup") { d in d.setMark(d.types[1].id, in: "CO", to: true); d.places.append(Place(stateCode: "MO", typeID: d.types[0].id, name: "Riverside", latitude: 37.2, longitude: -91.3, arrival: nil, departure: nil, notes: "")) }; store.history.clear() }
        switch part {
        case "menus":
            for i in NSApp.mainMenu!.items { if let s = i.submenu { s.delegate?.menuNeedsUpdate?(s); s.update() }; print("menu", i.title, "::", (i.submenu?.items ?? []).filter { !$0.isSeparatorItem && !$0.isHidden }.map { "\($0.title)\($0.keyEquivalent.isEmpty ? "" : " [\($0.keyEquivalentModifierMask.contains(.shift) ? "shift " : "")\($0.keyEquivalentModifierMask.contains(.command) ? "cmd " : "")\($0.keyEquivalent)]")\($0.isEnabled ? "" : " (off)")" }.joined(separator: ", ")) }
            await choose("Help", "Campadre Help"); await wait(0.8)
            let help = NSApp.windows.first { $0.isVisible && $0.title == "Campadre Help" }; check(help != nil, "Help opens its window", "\(NSApp.windows.map(\.title))")
            if let help { check(strings(help).contains { $0.contains("Mark a state") }, "and shows the guide") }
        case "undo":
            fill(); await wait(0.4); check(!on("Edit", "Undo"), "nothing to undo at first", title("Edit", "Undo"))
            let before = store.data; store.update("Mark Texas") { $0.setMark($0.types[0].id, in: "TX", to: true) }; await wait(0.4)
            check(title("Edit", "Undo") == "Undo Mark Texas" && on("Edit", "Undo"), "Edit offers Undo Mark Texas", title("Edit", "Undo"))
            await press("z", .command, code: 6); check(store.data == before, "and undoes it")
            check(title("Edit", "Redo") == "Redo Mark Texas", "Redo is offered", title("Edit", "Redo")); await press("z", [.command, .shift], code: 6); check(store.data != before, "Shift-Command-Z redoes it")
            store.update("Clear Map") { $0.clearTravels() }; await wait(0.3); check(store.data.places.isEmpty, "map cleared"); await press("z", .command, code: 6); check(store.data.places.count == 1, "Command-Z brings back a cleared map")
        case "typing":
            fill(); await open("Missouri", w); pin.edit(store.data.places[0]); await wait(1.2)
            guard let notes = all(w.contentView!).compactMap({ $0 as? NSTextView }).first(where: { !$0.isFieldEditor && $0.isEditable }) else { check(false, "notes box"); return }
            w.makeFirstResponder(notes); notes.insertText("Hello", replacementRange: notes.selectedRange()); await wait(0.5)
            check(pin.place?.notes == "Hello", "typed a note", pin.place?.notes ?? "-"); check(title("Edit", "Undo") == "Undo Typing", "Edit offers Undo Typing", title("Edit", "Undo"))
            await press("z", .command, code: 6); check(pin.place?.notes == "", "Command-Z takes the typing back", pin.place?.notes ?? "-")
            await press("z", [.command, .shift], code: 6); check(pin.place?.notes == "Hello", "and Shift-Command-Z returns it", pin.place?.notes ?? "-")
            pin.place?.typeID = store.data.types[2].id; await wait(0.5); check(title("Edit", "Undo") == "Undo Change Visit Type", "a later change comes first", title("Edit", "Undo"))
            await press("z", .command, code: 6); check(pin.place?.typeID == store.data.types[0].id && pin.place?.notes == "Hello", "and is undone on its own")
            await press("z", .command, code: 6); check(pin.place?.notes == "", "then the typing", pin.place?.notes ?? "-")
        case "view":
            fill(); check(!on("View", "Back to US Map"), "Back is off on the US map"); let narrow = w.minSize.width
            await press("+", .command); check(UserDefaults.standard.string(forKey: "textSize") == "large", "Command-plus makes text bigger", UserDefaults.standard.string(forKey: "textSize") ?? "-")
            await press("=", .command, code: 24); print("Command-= without Shift:", UserDefaults.standard.string(forKey: "textSize") ?? "-"); if on("View", "Bigger Text") { await choose("View", "Bigger Text") }; check(!on("View", "Bigger Text"), "and stops at the largest"); check(w.minSize.width > narrow, "the window's smallest size grows", "\(narrow) \(w.minSize)")
            await press("-", .command); await press("-", .command); check(!on("View", "Smaller Text"), "Command-minus goes back to the smallest")
            await open("Missouri", w); check(on("View", "Back to US Map"), "Back is on in a state"); await press("[", .command); await wait(1); check(w.title == "Campadre", "Command-[ goes back", w.title)
            w.makeFirstResponder(search(w)); await press("tab", []); print("focus was on", Swift.type(of: w.firstResponder!)); check(!(w.firstResponder is NSText), "focus is off the search box first"); await press("f", .command, code: 3); check(w.firstResponder is NSText, "Command-F goes to the search box", "\(String(describing: w.firstResponder))")
        case "files":
            check(!on("File", "Export"), "Export is off for an empty map"); fill(); await wait(0.4); let out = URL(filePath: UserDefaults.standard.string(forKey: "Out")!)
            let was = store.data, files = { (try? FileManager.default.contentsOfDirectory(atPath: out.path)) ?? [] }
            await choose("File", "Back Up"); await wait(0.6); check(files().contains { $0.hasSuffix(".campadre") }, "Back Up saves a backup", "\(files())")
            await choose("File", "Export"); await wait(0.6); check(files().contains { $0.hasSuffix(".csv") }, "Export saves a spreadsheet", "\(files())"); print(files())
            store.update("Clear Map") { $0.clearTravels() }; await choose("File", "Restore"); await wait(1)
            guard let ask = w.attachedSheet else { check(false, "Restore asks first"); return }
            print("asks:", strings(ask).filter { $0.count > 6 }.uniqued().prefix(2)); buttons(ask).first { $0.title == "Replace" }?.performClick(nil); await wait(1); check(store.data == was, "Restore brings the map back")
            check(title("Edit", "Undo") == "Undo Restore Backup", "and can be undone", title("Edit", "Undo")); UserDefaults.standard.set("csv", forKey: "pick"); await choose("File", "Restore"); await wait(1)
            print("wrong file:", w.attachedSheet.map { strings($0).filter { $0.count > 6 }.uniqued() } ?? []); check(store.data == was, "a wrong file changes nothing"); check(w.attachedSheet != nil, "and says so")
        case "trips":
            let p = planner!, today = CalendarDay.today
            check(on("View", "Visited") && on("View", "Trips") && item("View", "Trips")!.0.items[item("View", "Trips")!.1].keyEquivalent == "2", "View has Visited and Trips")
            await open("Missouri", w); await press("2", .command); check(w.title == "Trips", "Command-2 goes to Trips", w.title); check(!on("View", "Back to US Map"), "Back to US Map is off there")
            await press("1", .command); check(w.title == "Missouri" && on("View", "Back to US Map"), "Command-1 returns to the open state", w.title); await choose("View", "Trips"); check(w.title == "Trips", "and choosing Trips from the menu works")
            p.newTrip(); await wait(0.6); p.save(.init(name: "Test loop", start: today)); p.form = nil; await wait(0.6); check(w.title == "Test loop" && title("Edit", "Undo") == "Undo New Trip", "a new trip can be undone", title("Edit", "Undo"))
            check(!on("File", "Export"), "Export is off with only a trip"); check(on("File", "Back Up"), "Back Up is on")
            for (i, s) in [("NM", "One", 35.6, -105.9), ("AZ", "Two", 36.05, -112.12)].enumerated() { store.update("Add Stop") { $0.add(Stop(stateCode: s.0, name: s.1, latitude: s.2, longitude: s.3, typeID: $0.types[0].id, nights: i + 1), to: p.trip!.id) } }
            let one = p.trip!.stops[0]; p.setNights(4, of: one.id); await wait(0.4); check(title("Edit", "Undo") == "Undo Change Nights", "names a change of nights", title("Edit", "Undo")); await press("z", .command, code: 6); check(p.trip!.stops[0].nights == 1, "Command-Z puts the nights back")
            p.move(one.id, by: 1); await wait(0.4); check(title("Edit", "Undo") == "Undo Change Order", "names a change of order", title("Edit", "Undo")); await press("z", .command, code: 6); check(p.trip!.stops.map(\.name) == ["One", "Two"], "and undoes it"); await press("z", [.command, .shift], code: 6); check(p.trip!.stops.map(\.name) == ["Two", "One"], "and redoes it"); await press("z", .command, code: 6)
            await wait(0.5); check(strings(w).contains { $0.contains("Did you make it to One?") }, "asks about the stop whose day it is"); p.arrive(at: p.trip!.stops[0], in: p.trip!.id, on: today); await wait(0.4); check(store.data.places.count == 1 && title("Edit", "Undo") == "Undo Arrive", "names an arrival", title("Edit", "Undo")); check(on("File", "Export"), "Export is on once somewhere was visited")
            w.makeFirstResponder(nil); await press("f", .command, code: 3); check(w.firstResponder is NSText, "Command-F goes to the search box"); check(search(w)?.placeholderString == "Search for a stop to add" || search(w)?.placeholderAttributedString?.string == "Search for a stop to add", "which says it adds stops")
            let was = store.data, out = URL(filePath: UserDefaults.standard.string(forKey: "Out")!); await choose("File", "Back Up"); await wait(0.6); await choose("File", "Export"); await wait(0.6)
            let sheet = (try? FileManager.default.contentsOfDirectory(at: out, includingPropertiesForKeys: nil))?.first { $0.pathExtension == "csv" }.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""; check(sheet.contains("One") && !sheet.contains("Two"), "the spreadsheet has only the stop they made", sheet)
            store.update("Clear Map") { $0.clearTravels() }; await wait(0.5); check(w.title == "Trips" && store.data.trips.isEmpty, "clearing the map clears the trip"); await choose("File", "Restore"); await wait(1)
            guard let ask = w.attachedSheet else { check(false, "Restore asks first"); return }
            check(strings(ask).contains { $0.contains("1 trip") }, "the question counts trips"); buttons(ask).first { $0.title == "Replace" }?.performClick(nil); await wait(1); check(store.data == was && w.title == "Test loop", "Restore brings the trip back", w.title)
        case "tripmenus", "tripmenupin":
            let p = planner!, today = CalendarDay.today
            func key(_ menu: String, _ start: String) -> String { item(menu, start).map { let i = $0.0.items[$0.1]; return (i.keyEquivalentModifierMask.contains(.shift) ? "shift " : "") + i.keyEquivalent } ?? "none" }
            check(on("File", "New Trip") && key("File", "New Trip") == "n", "File has New Trip, Command-N", key("File", "New Trip")); check(item("Trip", "Add a Stop") != nil && !on("Trip", "Add a Stop"), "the Trip menu is off without a trip")
            if part == "tripmenupin" {
                fill(); store.update { $0.trips = [Trip(name: "Test loop", start: today.adding(3))] }; await open("Missouri", w); pin.startNew(store.data.types[1].id); await wait(0.4); pin.place?.name = "By the river"; await wait(0.8); let count = store.data.places.count
                await press("n", [.command, .shift]); await wait(1); guard let ask = w.attachedSheet else { check(false, "asks about the unsaved pin first", w.title); return }
                buttons(ask).first { $0.title == "Save" }?.performClick(nil); await wait(1.5); check(store.data.places.count == count + 1 && w.title == "Test loop" && p.isPlacing, "then saves it, and goes on to add a stop", "\(w.title) \(p.isPlacing)")
                p.stopPlacing(); UserDefaults.standard.set("visited", forKey: "mode"); await wait(1); pin.startNew(store.data.types[1].id); await wait(0.4); pin.place?.name = "Another"; await wait(0.8); await choose("File", "New Trip"); await wait(1); if let ask = w.attachedSheet { buttons(ask).first { $0.title == "Don't Save" }?.performClick(nil) }; await wait(2)
                check(w.attachedSheet.map { strings($0).contains("New trip") } ?? false, "New Trip opens its form after the question", "\(w.attachedSheet.map { strings($0) } ?? [])"); return
            }
            await press("n", .command); await wait(0.8); check(w.title == "Trips" && w.attachedSheet.map { strings($0).contains("New trip") } ?? false, "Command-N opens a new trip from the US map", w.title); p.form = nil; await wait(0.8)
            store.update { $0.trips = [Trip(name: "Test loop", start: today.adding(3), stops: [Stop(stateCode: "NM", name: "One", latitude: 35.6, longitude: -105.9), Stop(stateCode: "AZ", name: "Two", latitude: 36.05, longitude: -112.12)])] }; await wait(0.8)
            check(on("Trip", "Add a Stop") && key("Trip", "Add a Stop") == "shift n", "Add a Stop is on with a trip", key("Trip", "Add a Stop")); check(on("Trip", "Edit Trip") && on("Trip", "Show Whole Trip"), "so are the others"); check(item("Trip", "Move Stop Up") != nil && !on("Trip", "Move Stop Up") && !on("Trip", "Move Stop Down"), "moving a stop is off with none open")
            await press("1", .command); await press("n", [.command, .shift]); await wait(0.8); check(w.title == "Test loop" && p.isPlacing, "Shift-Command-N adds a stop from the other side", "\(w.title) \(p.isPlacing)"); p.stopPlacing()
            p.select(p.trip!.stops[1].id); await wait(0.6); check(on("Trip", "Move Stop Up") && !on("Trip", "Move Stop Down"), "with the last stop open, it can only move up"); await choose("Trip", "Move Stop Up"); check(p.trip!.stops.map(\.name) == ["Two", "One"], "and does", "\(p.trip!.stops.map(\.name))")
            await choose("Trip", "Edit Trip"); await wait(0.6); check(w.attachedSheet.map { strings($0).contains("Edit trip") } ?? false, "Edit Trip opens the form"); p.form = nil; await wait(0.8); let o = p.overviews; await choose("Trip", "Show Whole Trip"); check(p.overviews > o, "Show Whole Trip shows it")
        case "reopen":
            store.update("Setup") { $0.trips = [Trip(name: "T", start: .today)] }; await choose("Help", "Campadre Help"); await wait(0.8); w.performClose(nil); await wait(1.2)
            print("main showing after closing", main?.isVisible ?? false, "windows", NSApp.windows.filter(\.isVisible).map(\.title), "mode", UserDefaults.standard.string(forKey: "mode") ?? "visited")
            await choose("View", "Trips"); await wait(1.5); print("after View > Trips: showing", main?.isVisible ?? false, "title", main?.title ?? "none", "mode", UserDefaults.standard.string(forKey: "mode") ?? "visited")
            await choose("View", "Trips"); await wait(1); print("a second time:", main?.title ?? "none", UserDefaults.standard.string(forKey: "mode") ?? "visited")
            await choose("File", "New Trip"); await wait(1); print("New Trip: form", WholeApp.planner.form != nil, "sheets", main?.sheets.count ?? 0)
            check(UserDefaults.standard.string(forKey: "mode") == "trips", "the menu gets to the trips from a closed window")
        case "backupclosed", "exportclosed", "restoreclosed":
            store.update("Setup") { $0.setMark($0.types[0].id, in: "TX", to: true) }; let out = URL(filePath: UserDefaults.standard.string(forKey: "Out")!)
            func files() -> [String] { (try? FileManager.default.contentsOfDirectory(atPath: out.path)) ?? [] }
            if part == "restoreclosed" { await choose("File", "Back Up"); await wait(0.6) }
            await choose("Help", "Campadre Help"); await wait(0.8); w.performClose(nil); await wait(1.2); check(main?.isVisible != true, "the main window is closed")
            await choose("File", part == "backupclosed" ? "Back Up" : part == "exportclosed" ? "Export" : "Restore"); await wait(1.5); check(main?.isVisible == true, "it opens again")
            if part == "restoreclosed" { check(main?.attachedSheet.map { strings($0).contains { $0.contains("Replace your map") } } == true, "and Restore asks", "\(main?.attachedSheet.map { strings($0) } ?? [])") }
            else { check(files().contains { $0.hasSuffix(part == "backupclosed" ? ".campadre" : ".csv") }, "and the file is saved", "\(files())") }
        case "homegone":
            let home = StartPoint(name: "Home", address: "Made up", latitude: 41.2345, longitude: -96.5432), drives = planner.drives, a = Stop(stateCode: "NE", name: "A", latitude: 40.8, longitude: -99.7)
            store.update("Setup") { $0.trips = [Trip(name: "T", start: .today, stops: [a])]; $0.setHome(home) }; let route: [any Spot] = [home, a]; let looking = Task { await drives.fill(in: route) }; for _ in 0 ..< 60 where drives.drive(from: home, to: a) == nil { await wait(0.25) }; looking.cancel(); print("offline", drives.isOffline)
            let file = URL(filePath: UserDefaults.standard.string(forKey: "TravelDataFolder")!).appending(path: "drives.json"); func has() -> Bool { ((try? String(contentsOf: file, encoding: .utf8)) ?? "").contains("41.2345") }
            check(has(), "the drive from home is kept while it's in use"); store.update("Clear Everything") { $0 = .starter }; store.history.undo(); check(drives.drive(from: home, to: a) != nil, "and still there after Undo"); store.history.redo()
            NSApp.delegate!.applicationWillTerminate!(Notification(name: NSApplication.willTerminateNotification)); check(!has(), "nothing about home is left after quitting"); check(FileManager.default.fileExists(atPath: file.path), "(the file is there)")
        case "launchgone":
            let file = URL(filePath: UserDefaults.standard.string(forKey: "TravelDataFolder")!).appending(path: "drives.json"), text = try? String(contentsOf: file, encoding: .utf8); check(text != nil && !text!.contains("41.2345"), "what a power cut left behind goes the next time it opens", text ?? "no file")
        case "arrows":
            func at() -> String { let s = strings(w); return StateAtlas.shared.states.map(\.name).first { $0 != w.title && s.contains($0) } ?? "nowhere" }
            print("first responder", String(describing: w.firstResponder).prefix(80)); check(at() == "nowhere", "no state is pointed out before a key is pressed", at()); await press("down", []); await press("down", []); check(at() == "Oklahoma", "arrow keys work right after opening", at())
            await press("return", []); await wait(1.5); check(w.title == "Oklahoma", "Return opens the state", w.title); await press("[", .command); await wait(1.5); await press("down", []); check(at() == "Texas" || at() == "Oklahoma", "and they work after coming back", at())
            await open("Missouri", w); await press("[", .command); await wait(1.5); await press("down", []); print("after a searched state:", at(), String(describing: w.firstResponder).prefix(60)); check(at() != "nowhere", "and after a state found by searching")
            await press("2", .command); await wait(0.5); await press("1", .command); await wait(1); await press("down", []); check(at() != "nowhere", "and after a look at the trips", "\(at()) \(String(describing: w.firstResponder).prefix(60))")
            w.makeFirstResponder(nil); await press("f", .command); check(w.firstResponder is NSText, "Command-F still goes to the search box"); await wait(1); check(w.firstResponder is NSText, "and stays there")
        case "settingssmall":
            // Pretends to be on a small laptop.
            let old = NSScreen.main!.visibleFrame, small: @convention(block) (AnyObject) -> NSRect = { _ in NSRect(x: old.minX, y: old.minY, width: 1280, height: 700) }
            method_setImplementation(class_getInstanceMethod(NSScreen.self, #selector(getter: NSScreen.visibleFrame))!, imp_implementationWithBlock(small))
            for size in ["extraLarge", "standard"] {
                UserDefaults.standard.set(size, forKey: "textSize"); await wait(0.6); NSApp.mainMenu!.items[0].submenu!.items.firstIndex { $0.title.hasPrefix("Settings") }.map { NSApp.mainMenu!.items[0].submenu!.performActionForItem(at: $0) }; await wait(1.5)
                guard let s = NSApp.windows.first(where: { $0.isVisible && $0 !== w && !($0 is NSPanel) }) else { check(false, "Settings opens"); return }
                check(s.frame.height <= 700, "\(size): Settings fits the screen", "\(s.frame.height)"); let sv = all(s.contentView!).compactMap { $0 as? NSScrollView }.first; print("shows", Int(sv?.contentView.bounds.height ?? 0), "of", Int(sv?.documentView?.frame.height ?? 0)); if size == "extraLarge" { check((sv?.documentView?.frame.height ?? 0) > (sv?.contentView.bounds.height ?? 0) + 20, "and the rest scrolls") }; s.close(); await wait(0.4)
            }
        case "closeboth", "closebothtype", "closebothlose":
            let p = planner!; fill(); store.update { $0.trips = [Trip(name: "Test loop", start: CalendarDay.today.adding(3))] }; await open("Missouri", w)
            pin.startNew(part == "closebothtype" ? Place.noType : store.data.types[1].id); await wait(0.4); pin.place?.name = "By the river"; p.put(at: .init(latitude: 35.6, longitude: -105.9), in: StateAtlas.shared["NM"]!, name: "Santa Fe"); p.draft?.notes = "windy"; await wait(0.8); let count = store.data.places.count
            w.performClose(nil); await wait(1.5); guard let ask = w.attachedSheet ?? NSApp.windows.first(where: { $0 !== w && $0.isVisible && !buttons($0).isEmpty }) else { check(false, "asks before closing"); return }
            let said = strings(ask).filter { $0.count > 3 }.uniqued(), names = buttons(ask).map(\.title); print("asks:", said, names); check(said.contains { $0.contains("place") && $0.contains("stop") }, "one question covers both")
            let pick = part == "closeboth" ? "Save Both" : part == "closebothtype" ? "Save the Stop Only" : "Don't Save"; check(names.contains(pick), "it offers \(pick)", "\(names)"); buttons(ask).first { $0.title == pick }?.performClick(nil); await wait(1)
            check((store.data.places.count == count + 1) == (part == "closeboth") && (p.trip!.stops.count == 1) == (part != "closebothlose") && pin.place == nil && p.draft == nil, "and does it", "\(store.data.places.count - count) \(p.trip!.stops.count)")
        case "tripclose":
            let p = planner!; UserDefaults.standard.set("trips", forKey: "mode"); store.update { $0.trips = [Trip(name: "Test loop", start: CalendarDay.today.adding(3))] }; await wait(0.8); check(w.title == "Test loop", "on Trips", w.title)
            p.put(at: .init(latitude: 35.6, longitude: -105.9), in: StateAtlas.shared["NM"]!, name: "Santa Fe"); p.draft?.notes = "by the river"; await wait(0.8); w.performClose(nil); await wait(1.5)
            guard let ask = w.attachedSheet ?? NSApp.windows.first(where: { $0 !== w && $0.isVisible && !buttons($0).isEmpty }) else { check(false, "asks before closing", "visible \(w.isVisible)"); return }
            print("asks:", strings(ask).filter { $0.count > 3 }.uniqued().prefix(6), "buttons:", buttons(ask).map(\.title)); buttons(ask).first { $0.title == "Add Stop" }?.performClick(nil); await wait(1); check(p.trip?.stops.map(\.name) == ["Santa Fe"] && p.trip?.stops[0].notes == "by the river", "Add Stop keeps it")
        case "settingsxl":
            UserDefaults.standard.set("extraLarge", forKey: "textSize"); await wait(0.6); NSApp.mainMenu!.items[0].submenu!.items.firstIndex { $0.title.hasPrefix("Settings") }.map { NSApp.mainMenu!.items[0].submenu!.performActionForItem(at: $0) }; await wait(1.5)
            guard let s = NSApp.windows.first(where: { $0.isVisible && $0 !== w && !($0 is NSPanel) }) else { check(false, "Settings opens"); return }
            print("Settings", Int(s.frame.width), "x", Int(s.frame.height), "can be resized", s.styleMask.contains(.resizable), "scrolls", all(s.contentView!).compactMap { $0 as? NSScrollView }.map { "\(Int($0.contentView.bounds.height)) of \(Int($0.documentView?.frame.height ?? 0))" })
            UserDefaults.standard.set("standard", forKey: "textSize"); await wait(1); print("at standard size", Int(s.frame.height))
        case "updates", "updatesoff", "updatesreadonly":
            // The switch, the version and the button in Settings, with Sparkle itself behind them.
            func menu(_ start: String) { let m = NSApp.mainMenu!.items[0].submenu!; m.items.firstIndex { $0.title.hasPrefix(start) }.map { m.performActionForItem(at: $0) } }
            menu("Settings"); await wait(1.5)
            guard let s = NSApp.windows.first(where: { $0.isVisible && $0 !== w && !($0 is NSPanel) }) else { check(false, "Settings opens"); return }
            let said = strings(s); check(said.contains { $0.contains("Update automatically") }, "Settings has the switch", "\(said)"); check(said.contains { $0.hasPrefix("Version 1.0") }, "and the version"); check(said.contains { $0.contains(part == "updatesreadonly" ? "Applications folder" : "Checks GitHub once a day") }, "and explains it", "\(said.filter { $0.count > 30 })")
            func sw() -> NSSwitch? { all(s.contentView!).compactMap { $0 as? NSSwitch }.first }
            func set(_ k: String) -> Bool? { UserDefaults.standard.object(forKey: k) as? Bool }
            check(sw() != nil && (sw()?.state == .on) == (part != "updatesoff"), "the switch starts \(part != "updatesoff" ? "on" : "off")", "\(sw()?.state.rawValue ?? -9)")
            if part == "updatesreadonly" { check(sw()?.isEnabled == false, "and can't be used"); check(usable("Check for Updates…", s) == false && usable("About Campadre", s) == true, "nor can the button"); check(!on(NSApp.mainMenu!.items[0].title, "Check for Updates"), "nor the menu"); return }
            if part == "updates" { sw()?.performClick(nil); await wait(0.6); check(set("SUEnableAutomaticChecks") == false && sw()?.state == .off, "turning it off stops the daily check", "\(String(describing: set("SUEnableAutomaticChecks")))") }
            sw()?.performClick(nil); await wait(0.6); check(set("SUEnableAutomaticChecks") == true && sw()?.state == .on, "turning it on starts it again")
            // The checkbox in Sparkle's own window writes this.
            UserDefaults.standard.set(false, forKey: "SUAutomaticallyUpdate"); await wait(0.8); check(sw()?.state == .off && set("SUEnableAutomaticChecks") == false, "unchecking it in the update window turns the switch off too", "\(sw()?.state.rawValue ?? -9)")
            sw()?.performClick(nil); await wait(0.6); check(sw()?.state == .on && set("SUAutomaticallyUpdate") == true && set("SUEnableAutomaticChecks") == true, "and the switch brings all of it back")
            check(on(NSApp.mainMenu!.items[0].title, "Check for Updates"), "Check for Updates is in the app's menu"); check(strings(s).contains { $0.hasPrefix("Last checked") || $0 == "Not checked yet" }, "Settings says when it last checked", "\(strings(s))")
            await wait(8); UserDefaults.standard.set(Date(timeIntervalSince1970: 1_790_000_000), forKey: "SULastCheckTime"); check(usable("Check for Updates…", s) == true, "the button is ready"); nonisolated(unsafe) var shown: [String] = []
            // Sparkle's message holds everything else up until it's answered, so only a timer like this gets a turn.
            RunLoop.main.add(Timer(timeInterval: 4, repeats: false) { _ in MainActor.assumeIsolated { for x in NSApp.windows where x.isVisible && x !== w && x !== s { shown += strings(x).uniqued(); buttons(x).last?.performClick(nil) }; if NSApp.modalWindow != nil { NSApp.abortModal() } } }, forMode: .common)
            push("Check for Updates…", s); await wait(6); print("it said:", shown.prefix(6)); check(!shown.isEmpty, "pressing it shows what it finds"); check(strings(s).contains { $0.hasPrefix("Last checked today") }, "and that changes after checking", "\(strings(s))")
        case "install", "installcancel", "installonquit", "tampered", "badlist", "current", "wrongkey":
            atexit { print("app quit") }; let count = store.data.places.count
            if ["install", "installcancel"].contains(part) { pin.startNew(store.data.types[1].id); await wait(0.4); pin.place?.name = "By the river"; pin.place?.notes = "typed before updating"; await wait(0.5) }
            if part == "installonquit" {
                RunLoop.main.add(Timer(timeInterval: 8, repeats: false) { _ in MainActor.assumeIsolated { NSApp.terminate(nil) } }, forMode: .common)
                await wait(15); check(false, "it quits"); return
            }
            let began = Date.now; NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: nil) { _ in print("will quit after", Int(Date.now.timeIntervalSince(began)), "s") }
            // Answers each window as it comes up, the way a person would. Timers still fire while a question holds everything else up.
            nonisolated(unsafe) var last = "", seen = "", refused = false
            RunLoop.main.add(Timer(timeInterval: 0.5, repeats: true) { _ in MainActor.assumeIsolated {
                for x in NSApp.windows where x.isVisible && x !== w && x.contentView != nil && !buttons(x).isEmpty {
                    let names = buttons(x).filter(\.isEnabled).map(\.title), said = strings(x).uniqued().filter { $0.count > 3 && !names.contains($0) && !$0.contains("application icon") }, all = "\(said.prefix(9)) \(names)"
                    if all != last { last = all; seen += all; print("\(Int(Date.now.timeIntervalSince(began)))s window:", String(all.prefix(520))) }
                    @MainActor func click(_ n: String) { if let b = buttons(x).first(where: { $0.title == n }) { print("  clicking", n); NSApp.sendAction(b.action!, to: b.target, from: b) } }
                    if names.contains("Install Update") { click("Install Update") } else if names.contains("Install and Relaunch") { click("Install and Relaunch") }
                    else if names.contains("Save") && names.contains("Cancel") { if part == "installcancel" && !refused { refused = true; click("Cancel") } else { click("Save") } }
                    else if names.contains("OK") { click("OK") } else if said.contains(where: { $0.contains("rror") }) { buttons(x).last?.performClick(nil) }
                } } }, forMode: .common)
            await choose(NSApp.mainMenu!.items[0].title, "Check for Updates"); await wait(part == "install" ? 24 : 7)
            switch part {
            case "install": check(false, "it quits to install", seen)
            case "installcancel": check(refused && pin.hasChanges && store.data.places.count == count, "Cancel keeps the app open with the place still unsaved", seen); NSApp.terminate(nil); await wait(6)
            case "current": check(seen.contains("up to date"), "it says there's nothing newer", seen)
            default: check(seen.contains("improperly signed"), "it refuses the update", seen)
            }
        case "about", "aboutsettings":
            func menu(_ start: String) { let m = NSApp.mainMenu!.items[0].submenu!; m.items.firstIndex { $0.title.hasPrefix(start) }.map { m.performActionForItem(at: $0) } }
            if part == "about" { menu("About") } else { menu("Settings"); await wait(1.5); if let s = NSApp.windows.first(where: { $0.isVisible && $0.title.hasSuffix("Settings") }) { push("About Campadre", s) } }
            await wait(1.2); guard let a = NSApp.windows.first(where: { $0.isVisible && $0.title == "About Campadre" }) else { check(false, "About opens", "\(NSApp.windows.filter(\.isVisible).map(\.title))"); return }
            let said = strings(a).uniqued(); print(said); for part in ["Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")!)", "Keep track of the states", "MIT license", "bradpennsy"] { check(said.contains { $0.contains(part) }, "it says “\(part)”") }
            check(!a.styleMask.contains(.resizable) && a.standardWindowButton(.miniaturizeButton)?.isEnabled != true, "it's a small fixed window", "\(a.styleMask)"); print("size", a.frame.size)
            check(said.contains { $0.contains("View on GitHub") }, "it links to GitHub"); push("Credits", a); await wait(1)
            guard let sheet = a.attachedSheet else { check(false, "Credits open"); return }
            let credits = strings(sheet).joined(separator: " "); for part in ["us-atlas", "Michael Bostock", "Sparkle", "Andy Matuschak", "Permission to use, copy, modify"] { check(credits.contains(part), "credits have “\(part)”", String(credits.prefix(300))) }
            push("Done", sheet); await wait(0.8); check(a.attachedSheet == nil, "Done closes them"); menu("About"); await wait(0.5); check(NSApp.windows.filter { $0.isVisible && $0.title == "About Campadre" }.count == 1, "there's only ever one")
        case "settings":
            store.update { d in d.trips = [Trip(name: "Test loop", start: .today)] }; NSApp.mainMenu!.items[0].submenu!.items.firstIndex { $0.title.hasPrefix("Settings") }.map { NSApp.mainMenu!.items[0].submenu!.performActionForItem(at: $0) }; await wait(1.2)
            guard let s = NSApp.windows.first(where: { $0.isVisible && $0 !== w && !($0 is NSPanel) }) else { check(false, "Settings opens", "\(NSApp.windows.map(\.title))"); return }
            print("window", s.title); check(strings(s).contains { $0.contains("1 trip") }, "Settings counts trips", "\(strings(s))"); check(strings(s).contains { $0.contains("Point out drives longer than") }, "and has the drive limit")
            let step = all(s.contentView!).compactMap { $0 as? NSStepper }.first; check(step != nil, "with a stepper"); step?.performClick(nil); if let step { step.integerValue += 0; _ = step.accessibilityPerformIncrement(); await wait(0.4) }; print("limit now", UserDefaults.standard.object(forKey: PreferenceKey.longDrive) ?? "unset"); check(UserDefaults.standard.integer(forKey: PreferenceKey.longDrive) != 0, "which changes it")
            let b = all(s.contentView!).compactMap { $0 as? NSButton }; print("buttons", b.map { "\($0.title) \($0.isEnabled ? "on" : "off")" }); await choose("Help", "Campadre Help"); check(NSApp.windows.contains { $0.isVisible && $0.title == "Campadre Help" }, "Help opens too")
        case "close", "closetyped", "closesaved", "quit", "quitcancel", "quitboth", "quitclean":
            fill(); await open("Missouri", w)
            if part == "closesaved" { pin.edit(store.data.places[0]); pin.place?.notes = "changed" } else { pin.startNew(part == "close" ? Place.noType : store.data.types[1].id); await wait(0.4); pin.place?.name = "By the river" }
            await wait(0.8); let count = store.data.places.count
            if part.hasPrefix("quit") {
                // Quitting runs its own loop, where only timers like these still fire.
                func at(_ s: Double, _ f: @escaping @MainActor () -> Void) { RunLoop.main.add(Timer(timeInterval: s, repeats: false) { _ in MainActor.assumeIsolated(f) }, forMode: .common) }
                atexit { print("app quit") }; let p = planner!
                if part == "quitboth" { store.update { $0.trips = [Trip(name: "Test loop", start: CalendarDay.today.adding(3))] }; p.put(at: .init(latitude: 35.6, longitude: -105.9), in: StateAtlas.shared["NM"]!, name: "Santa Fe"); p.draft?.notes = "windy"; await wait(0.8) }
                if part == "quitclean" { pin.discard(); await wait(0.5); atexit { print("ALL OK") } }
                func question() -> NSWindow? { w.attachedSheet ?? NSApp.windows.first { $0 !== w && $0.isVisible && !buttons($0).isEmpty } }
                let pick = part == "quitboth" ? "Save Both" : part == "quitcancel" ? "Cancel" : "Save"
                at(0.1) { print("quitting"); NSApp.terminate(nil) }
                at(1.8) { let ask = question(); check((ask != nil) == (part != "quitclean"), "asks before quitting"); if let ask { print("asks:", strings(ask).filter { $0.count > 3 }.uniqued().prefix(3), buttons(ask).map(\.title)); let b = buttons(ask).first { $0.title == pick }; check(b != nil, "offers \(pick)"); if part != "quitcancel" { atexit { print("ALL OK") } }; b?.performClick(nil) } }
                at(3.5) { check(part == "quitcancel" && question() == nil && pin.hasChanges && store.data.places.count == count, "Cancel keeps the app open with the place still unsaved", "another question: \(question() != nil) places \(store.data.places.count - count)"); print(failures == 0 ? "ALL OK" : "\(failures) FAILED") }
                await wait(8); return
            }
            w.performClose(nil)
            await wait(1.5); let ask = w.attachedSheet ?? NSApp.windows.first { $0 !== w && $0.isVisible && !buttons($0).isEmpty }
            guard let ask else { check(false, "asks before closing", "visible \(w.isVisible)"); return }
            print("asks:", strings(ask).filter { $0.count > 3 }.uniqued().prefix(6), "buttons:", buttons(ask).map(\.title))
            let names = buttons(ask).map(\.title); check(names.contains("Save") == (part != "close"), "Save is offered only when it can be saved", "\(names)")
            if part != "close" { buttons(ask).first { $0.title == "Save" }?.performClick(nil); await wait(1); check(part == "closesaved" ? store.data.places[0].notes == "changed" : store.data.places.count == count + 1, "Save keeps it") }
            else { buttons(ask).first { $0.title == "Don't Save" }?.performClick(nil); await wait(1); check(store.data.places.count == count && pin.place == nil, "Don't Save drops it") }
        // What the new version runs when an update opens it again.
        case "": await wait(20)
        default: check(false, "there is a part called \(part)")
        }
    }
}
/// Stands in for the system's file windows, which a hidden app can't show: saves to, and opens from, the test folder.
struct StandInExporter<D: FileDocument>: ViewModifier {
    @Binding var isPresented: Bool; let document: D?; let type: UTType; let name: String?; let done: (Result<URL, Error>) -> Void
    func body(content: Content) -> some View { content.onChange(of: isPresented) { if isPresented, let saved = document as? SavedFile {
        let url = URL(filePath: UserDefaults.standard.string(forKey: "Out")!).appending(path: name ?? "x").appendingPathExtension(for: type)
        done(Result { try saved.contents.write(to: url, originalContentsURL: nil); return url }); isPresented = false } } }
}
struct StandInImporter: ViewModifier {
    @Binding var isPresented: Bool; let done: (Result<URL, Error>) -> Void
    func body(content: Content) -> some View { content.onChange(of: isPresented) { if isPresented { let out = URL(filePath: UserDefaults.standard.string(forKey: "Out")!)
        isPresented = false; done(Result { try FileManager.default.contentsOfDirectory(at: out, includingPropertiesForKeys: nil).first { $0.pathExtension == UserDefaults.standard.string(forKey: "pick") ?? "campadre" }! }) } } }
}
extension View {
    func standInExporter<D: FileDocument>(isPresented: Binding<Bool>, document: D?, contentType: UTType, defaultFilename: String?, onCompletion: @escaping (Result<URL, Error>) -> Void) -> some View { modifier(StandInExporter(isPresented: isPresented, document: document, type: contentType, name: defaultFilename, done: onCompletion)) }
    func standInImporter(isPresented: Binding<Bool>, allowedContentTypes: [UTType], onCompletion: @escaping (Result<URL, Error>) -> Void) -> some View { modifier(StandInImporter(isPresented: isPresented, done: onCompletion)) }
}
extension Array where Element: Hashable { func uniqued() -> [Element] { var s = Set<Element>(); return filter { s.insert($0).inserted } } }
extension PinDraft { @MainActor func startNew(_ type: UUID) { add(Place(stateCode: "MO", typeID: type, name: "", latitude: 38, longitude: -92, arrival: nil, departure: nil, notes: "")) } }
