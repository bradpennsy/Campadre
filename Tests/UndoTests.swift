import Foundation
import Testing

@MainActor
struct UndoTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "TravelMapUndoTests-\(UUID().uuidString)")
    let store: TravelStore
    let pin: PinDraft
    let moab: Place
    var history: UndoHistory { store.history }

    init() {
        store = TravelStore(folder: folder, photos: PhotoFiles(folder: folder.appending(path: "Photos"), discard: { try? FileManager.default.removeItem(at: $0) }))
        pin = PinDraft(store: store)
        moab = Place(stateCode: "UT", typeID: store.data.types[1].id, name: "Moab", latitude: 38.57, longitude: -109.55, notes: "Red rock")
        store.update { [moab] in $0.places = [moab] }
        store.history.clear()
    }

    func photo(_ name: String) throws -> String {
        try FileManager.default.createDirectory(at: store.photos.folder, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: store.photos.url(for: name))
        return name
    }

    @Test func mapChangesGoBackAndForth() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let start = store.data, camped = start.types[1].id
        store.update("Mark Ohio") { $0.setMark(camped, in: "OH", to: true) }
        store.update("Clear Map") { $0.clearTravels() }
        let cleared = store.data
        #expect(history.undos.map(\.name) == ["Mark Ohio", "Clear Map"])
        history.undo()
        #expect(store.data.marks(in: "OH") == [camped] && store.data.places == [moab])
        #expect(history.redos.map(\.name) == ["Clear Map"])
        history.undo()
        #expect(store.data == start)
        #expect(TravelStore(folder: folder).data == start)
        history.undo()
        #expect(store.data == start)
        history.redo()
        history.redo()
        history.redo()
        #expect(store.data == cleared && history.redos.isEmpty)
        history.undo()
        // A new change leaves nothing to redo.
        store.update("Mark Iowa") { $0.setMark(camped, in: "IA", to: true) }
        #expect(history.redos.isEmpty)
        #expect(history.undos.map(\.name) == ["Mark Ohio", "Mark Iowa"])
    }

    @Test func nothingChangedIsNothingToUndo() {
        defer { try? FileManager.default.removeItem(at: folder) }
        store.update("Rename Visit Type") { $0.rename($0.types[0].id, to: "  ") }
        #expect(history.undos.isEmpty)
    }

    @Test func oneSweepThroughColorsIsOneStep() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let id = store.data.types[0].id, start = store.data
        for hex in ["111111", "222222", "333333"] { store.update("Change Color", merging: "one opening") { $0.setColor(hex, for: id) } }
        store.update("Change Color", merging: "another") { $0.setColor("444444", for: id) }
        #expect(history.undos.count == 2)
        history.undo()
        #expect(store.data.types[0].colorHex == "333333")
        history.undo()
        #expect(store.data == start)
        history.redo()
        #expect(store.data.types[0].colorHex == "333333")
    }

    @Test func anOldLimitKeepsTheLatestHundred() {
        defer { try? FileManager.default.removeItem(at: folder) }
        for i in 1...105 { store.update("Rename \(i)") { $0.rename($0.types[0].id, to: "Name \(i)") } }
        #expect(history.undos.count == 100 && history.undos.first?.name == "Rename 6")
    }

    @Test func aDeletedPlaceComesBackWithItsPictures() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let a = try photo("a.jpg")
        store.update { $0.places[0].photos = [a] }
        let saved = store.data
        pin.edit(store.data.places[0])
        pin.delete()
        #expect(store.data.places.isEmpty && store.photos.exists(a))
        history.undo()
        #expect(store.data == saved)
        store.finishForGood()
        #expect(store.photos.exists(a))
        store.update { $0.clearTravels() }
        store.finishForGood()
        #expect(!store.photos.exists(a) && history.undos.isEmpty)
    }

    @Test func picturesStayIfTheMapCouldNotBeSaved() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let a = try photo("a.jpg")
        store.update { $0.places[0].photos = [a] }
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        store.update { $0.clearTravels() }
        store.finishForGood()
        #expect(store.photos.exists(a))
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        store.retrySaving()
        store.finishForGood()
        #expect(!store.photos.exists(a))
    }

    @Test func anOpenPinIsUndoneFirstAndOnItsOwn() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        store.update("Mark Ohio") { $0.setMark($0.types[0].id, in: "OH", to: true) }
        let before = store.data, other = store.data.types[2].id
        pin.edit(moab)
        pin.move(latitude: 38.6, longitude: -109.5, state: "UT")
        pin.place?.typeID = other
        pin.place?.notes = "R"
        pin.place?.notes = "Re"
        pin.place?.arrival = CalendarDay(year: 2024, month: 5, day: 1)
        pin.attach(try photo("a.jpg"), to: pin.session)
        #expect(history.undos.map(\.name) == ["Mark Ohio", "Move Pin", "Change Visit Type", "Typing", "Change Dates", "Add Photos"])
        history.undo()
        #expect(pin.place?.photos == [])
        history.redo()
        #expect(pin.place?.photos == ["a.jpg"])
        for _ in 1...3 { history.undo() }
        #expect(pin.place?.notes == "Red rock" && pin.place?.typeID == other)
        history.undo()
        history.undo()
        #expect(pin.place == moab && !pin.hasChanges)
        #expect(store.data == before)
        // With the pin as it was, the change before it is next.
        history.undo()
        #expect(store.data.marks(in: "OH").isEmpty && pin.place == moab)
    }

    @Test func closingAPinForgetsItsStepsButNotTheMaps() {
        defer { try? FileManager.default.removeItem(at: folder) }
        pin.edit(moab)
        pin.place?.name = "Moab KOA"
        pin.save()
        #expect(history.undos.map(\.name) == ["Edit Place"])
        history.undo()
        #expect(store.data.places == [moab])
        pin.edit(moab)
        pin.place?.name = "Something"
        pin.discard()
        #expect(history.undos.isEmpty && history.redos.map(\.name) == [])
    }

    @Test func undoingInAPinSurvivesADeletedType() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let (first, second, third) = (store.data.types[0].id, store.data.types[1].id, store.data.types[2].id)
        pin.edit(moab)
        pin.place?.typeID = first
        pin.place?.notes = "Changed"
        pin.place?.typeID = third
        store.update("Delete Visit Type") { $0.deleteType(first, movingTo: nil) }
        pin.mapChanged()
        history.undo()
        pin.mapChanged()
        #expect(store.data.type(first) != nil)
        history.redo()
        pin.mapChanged()
        #expect(store.data.type(first) == nil && pin.place?.typeID == third)
        while !history.undos.isEmpty, pin.place != moab { history.undo(); pin.mapChanged() }
        #expect(pin.place == moab && second == moab.typeID)
    }
}
