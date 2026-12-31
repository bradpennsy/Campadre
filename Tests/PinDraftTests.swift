import Foundation
import Testing

@MainActor
struct PinDraftTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "CampadrePinTests-\(UUID().uuidString)")
    let store: TravelStore
    let pin: PinDraft
    let moab: Place

    init() {
        store = TravelStore(folder: folder, photos: PhotoFiles(folder: folder.appending(path: "Photos"), discard: { try? FileManager.default.removeItem(at: $0) }))
        pin = PinDraft(store: store)
        moab = Place(stateCode: "UT", typeID: store.data.types[1].id, name: "Moab", latitude: 38.57, longitude: -109.55, notes: "Red rock")
        store.update { [moab] in $0.places = [moab] }
    }

    func new(_ name: String = "") -> Place { Place(stateCode: "CO", typeID: store.data.types[0].id, name: name, latitude: 39, longitude: -105) }

    /// Stands in for a picture that was copied in.
    func photo(_ name: String) throws -> String {
        try FileManager.default.createDirectory(at: store.photos.folder, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: store.photos.url(for: name))
        return name
    }

    @Test func onlyRealChangesAreAskedAbout() {
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(!pin.hasChanges)
        pin.edit(moab)
        #expect(!pin.hasChanges)
        pin.place?.notes = "Red rock, windy"
        #expect(pin.hasChanges)
        pin.place?.notes = "Red rock"
        #expect(!pin.hasChanges)
        pin.move(latitude: 38.6, longitude: -109.5, state: "UT")
        #expect(pin.hasChanges)

        // A new pin that has only been placed or found by search is quick to redo.
        pin.add(new("Estes Park"))
        pin.move(latitude: 40, longitude: -106, state: "CO")
        #expect(!pin.hasChanges)
        pin.place?.notes = "Elk"
        #expect(pin.hasChanges)
        pin.discard()
        #expect(!pin.hasChanges)
        #expect(store.data.places == [moab])
    }

    @Test func aNewPlaceNeedsATypeBeforeItIsSaved() {
        defer { try? FileManager.default.removeItem(at: folder) }
        pin.add(Place(stateCode: "CO", typeID: Place.noType, name: "Estes Park", latitude: 40, longitude: -105))
        #expect(pin.isMissingType && !pin.hasChanges)
        pin.mapChanged()
        #expect(pin.isMissingType)
        #expect(pin.save() == nil)
        #expect(pin.place?.name == "Estes Park" && store.data.places == [moab])
        pin.place?.typeID = store.data.types[2].id
        #expect(!pin.isMissingType && pin.hasChanges)
        #expect(pin.save()?.typeID == store.data.types[2].id)
        #expect(store.data.places.count == 2)
    }

    @Test func aSearchedNameIsReplacedButATypedOneStays() {
        defer { try? FileManager.default.removeItem(at: folder) }
        pin.add(new("Estes Park"))
        pin.move(latitude: 40, longitude: -106, state: "CO", name: "Granby")
        #expect(pin.place?.name == "Granby")
        #expect(!pin.hasChanges)
        pin.place?.name = "Our spot"
        pin.move(latitude: 41, longitude: -106, state: "WY", name: "Laramie")
        #expect(pin.place?.name == "Our spot")
        #expect(pin.place?.stateCode == "WY")
    }

    @Test func savingAddsOrReplaces() {
        defer { try? FileManager.default.removeItem(at: folder) }
        pin.add(new("Estes Park"))
        #expect(pin.save()?.name == "Estes Park")
        #expect(pin.place == nil)
        #expect(store.data.places.map(\.name) == ["Moab", "Estes Park"])
        pin.edit(moab)
        pin.place?.name = "Moab KOA"
        pin.save()
        #expect(TravelStore(folder: folder).data.places.map(\.name) == ["Moab KOA", "Estes Park"])
    }

    @Test func aClearedPinCannotBeSavedBack() {
        defer { try? FileManager.default.removeItem(at: folder) }
        pin.edit(moab)
        pin.place?.notes = "Changed"
        store.update { $0.clearTravels() }
        // Even if the view hasn't caught up yet.
        #expect(pin.save() == nil)
        #expect(store.data.places.isEmpty)
        #expect(pin.place == nil)
    }

    @Test func aRestoredVersionIsNotOverwritten() {
        defer { try? FileManager.default.removeItem(at: folder) }
        pin.edit(moab)
        pin.place?.notes = "Changed"
        store.update { $0.places[0].notes = "From the backup" }
        pin.mapChanged()
        #expect(pin.place == nil)
        #expect(store.data.places[0].notes == "From the backup")
    }

    @Test func newDatesFromATripKeepWhatIsBeingTyped() {
        defer { try? FileManager.default.removeItem(at: folder) }
        func day(_ day: Int) -> CalendarDay { CalendarDay(year: 2027, month: 4, day: day) }
        store.update { ($0.places[0].arrival, $0.places[0].departure) = (day(3), day(7)) }
        pin.edit(store.data.places[0])
        pin.place?.notes = "A long note"
        // Reaching the next stop early ends this stay that day.
        store.update { $0.places[0].departure = day(5) }
        pin.mapChanged()
        #expect(pin.place?.notes == "A long note" && pin.place?.departure == day(5) && pin.hasChanges)
        pin.save()
        #expect(store.data.places[0].notes == "A long note" && store.data.places[0].departure == day(5))

        // A day changed here by hand stays, unless leaving would then come first.
        pin.edit(store.data.places[0])
        pin.place?.departure = day(9)
        store.update { $0.places[0].departure = day(4) }
        pin.mapChanged()
        #expect(pin.place?.departure == day(9))
        pin.discard()
        pin.edit(store.data.places[0])
        pin.place?.arrival = day(4)
        store.update { ($0.places[0].arrival, $0.places[0].departure) = (day(1), day(2)) }
        pin.mapChanged()
        #expect(pin.place?.arrival == day(4) && pin.place?.departure == nil)
    }

    @Test func undoingWhatChangedItsDatesPutsThemBack() {
        defer { try? FileManager.default.removeItem(at: folder) }
        func day(_ day: Int) -> CalendarDay { CalendarDay(year: 2027, month: 4, day: day) }
        store.update { ($0.places[0].arrival, $0.places[0].departure) = (day(3), day(7)) }
        pin.edit(store.data.places[0])
        pin.place?.notes = "A long note"
        store.update("Arrive") { $0.places[0].departure = day(5) }
        pin.mapChanged()
        store.history.undo()
        pin.mapChanged()
        #expect(pin.place?.notes == "A long note" && pin.place?.departure == day(7))
        store.history.undo()
        #expect(pin.place?.notes == "Red rock" && !pin.hasChanges)
        for _ in 1...2 { store.history.redo(); pin.mapChanged() }
        #expect(pin.place?.notes == "A long note" && pin.place?.departure == day(5))
    }

    @Test func newDatesReachTheTripThePinIsIn() {
        defer { try? FileManager.default.removeItem(at: folder) }
        func day(_ day: Int) -> CalendarDay { CalendarDay(year: 2027, month: 4, day: day) }
        store.update { data in
            data.places[0].arrival = day(5)
            data.places.append(Place(stateCode: "CO", typeID: data.types[0].id, name: "Estes Park", latitude: 40.4, longitude: -105.5, arrival: day(8), departure: day(9)))
            data.trips = [Trip(name: "Spring", start: day(1), stops: data.places.map { Stop($0) })]
        }
        pin.edit(store.data.places[1])
        pin.place?.arrival = day(2)
        pin.place?.departure = day(4)
        pin.save()
        #expect(store.data.trips[0].stops.map(\.placeID) == [store.data.places[1].id, store.data.places[0].id])
    }

    @Test func deletingATypeKeepsTheOpenPin() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let (old, target) = (store.data.types[1].id, store.data.types[2].id)
        pin.edit(moab)
        pin.place?.notes = "Changed"
        store.update { $0.deleteType(old, movingTo: target) }
        pin.mapChanged()
        #expect(pin.place?.typeID == target)
        #expect(pin.place?.notes == "Changed")
        pin.save()
        #expect(store.data.places[0].typeID == target)

        pin.add(new())
        store.update { $0.deleteType($0.types[0].id, movingTo: nil) }
        pin.mapChanged()
        #expect(pin.isMissingType)
        #expect(!pin.hasChanges)
    }

    @Test func picturesBelongToTheOpeningTheyWereAddedIn() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        pin.edit(moab)
        let first = pin.session
        pin.copying[first] = 1
        #expect(pin.isCopyingPhotos && pin.hasChanges)
        pin.attach(try photo("a.jpg"), to: first)
        #expect(pin.place?.photos == ["a.jpg"])
        pin.discard()
        #expect(!store.photos.exists("a.jpg"))

        // The same pin again, while the last of the first batch is still arriving.
        pin.edit(moab)
        #expect(!pin.isCopyingPhotos)
        pin.attach(try photo("late.jpg"), to: first)
        #expect(pin.place?.photos == [])
        #expect(!store.photos.exists("late.jpg"))
        pin.attach(try photo("b.jpg"), to: pin.session)
        pin.save()
        #expect(store.data.places[0].photos == ["b.jpg"])
        #expect(store.photos.exists("b.jpg"))
    }

    @Test func aFailedSaveIsRememberedUntilItWorks() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(!store.isUnsaved)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        pin.edit(moab)
        pin.place?.notes = "Changed"
        pin.save()
        store.retrySaving()
        #expect(store.isUnsaved && store.problem != nil)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        store.retrySaving()
        #expect(!store.isUnsaved && store.problem == nil)
        #expect(TravelStore(folder: folder).data.places[0].notes == "Changed")
    }

    @Test func aRenameCountsOnceFinished() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let id = store.data.types[1].id
        store.renaming = (id, "Tent camping")
        #expect(store.data.types[1].name == "Camped")
        store.finishRename()
        #expect(TravelStore(folder: folder).data.types[1].name == "Tent camping")
        store.renaming = (id, "  ")
        store.finishRename()
        store.finishRename()
        #expect(store.data.types[1].name == "Tent camping")
    }
}
