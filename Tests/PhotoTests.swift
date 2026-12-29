import AppKit
import Testing

@MainActor
struct PhotoTests {
    let root = FileManager.default.temporaryDirectory.appending(path: "TravelMapPhotoTests-\(UUID().uuidString)")

    /// A store whose removed pictures go to a folder standing in for the Trash.
    func store(_ name: String = "map") throws -> TravelStore {
        let trash = root.appending(path: "Trash"), folder = root.appending(path: name)
        try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
        return TravelStore(folder: folder, photos: PhotoFiles(folder: folder.appending(path: "Photos")) {
            try? FileManager.default.moveItem(at: $0, to: trash.appending(path: $0.lastPathComponent))
        })
    }

    func picture(_ name: String) throws -> URL {
        let url = root.appending(path: "originals/\(name)")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 40, pixelsHigh: 30, bitsPerSample: 8, samplesPerPixel: 4,
                                                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        try #require(rep.representation(using: .png, properties: [:])).write(to: url)
        return url
    }

    func files(_ path: String) -> Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: root.appending(path: path).path)) ?? [])
    }

    func place(_ store: TravelStore, photos: [String]) -> Place {
        Place(stateCode: "UT", typeID: store.data.types[0].id, name: "Moab", latitude: 38.57, longitude: -109.55, photos: photos)
    }

    @Test func aPictureIsCopiedAndTheOriginalLeftAlone() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try self.store(), original = try picture("Red rock.png")
        let first = try store.photos.add(original), second = try store.photos.add(original)
        #expect(first != second)
        #expect(first.hasPrefix("Red rock ") && first.hasSuffix(".png"))
        #expect(files("originals") == ["Red rock.png"])
        try FileManager.default.removeItem(at: original)
        #expect(store.photos.exists(first))
    }

    @Test func aLinkBringsInThePictureItselfNotTheLink() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try self.store(), original = try picture("Red rock.png"), link = root.appending(path: "Shortcut")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: original)
        let name = try store.photos.add(link)
        try FileManager.default.removeItem(at: original)
        #expect(store.photos.exists(name))
        #expect(name.hasPrefix("Shortcut ") && name.hasSuffix(".png"))
    }

    @Test func otherFilesAreRefused() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try self.store(), text = root.appending(path: "notes.jpg")
        try Data("not a picture".utf8).write(to: text)
        #expect(throws: PhotoFiles.NotAPicture.self) { try store.photos.add(text) }
        #expect(files("map/Photos").isEmpty)
    }

    @Test func removedPicturesGoToTheTrashOnQuittingAndOthersStay() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try self.store()
        let a = try store.photos.add(picture("a.png")), b = try store.photos.add(picture("b.png"))
        store.update { $0.places = [place(store, photos: [a, b])] }
        #expect(TravelStore(folder: root.appending(path: "map")).data.places.first?.photos == [a, b])
        store.update { $0.places[0].photos = [b] }
        // Until then the change can be undone.
        #expect(files("Trash").isEmpty)
        #expect(files("map/Photos") == [a, b])
        store.finishForGood()
        #expect(files("Trash") == [a])
        #expect(files("map/Photos") == [b])
        store.update { $0.clearTravels() }
        store.finishForGood()
        #expect(files("Trash") == [a, b])
    }

    @Test func picturesStayWhenTheChangeCouldNotBeSaved() throws {
        let folder = root.appending(path: "map")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
            try? FileManager.default.removeItem(at: root)
        }
        let store = try self.store()
        let a = try store.photos.add(picture("a.png"))
        store.update { $0.places = [place(store, photos: [a])] }
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        store.update { $0.places = [] }
        store.finishForGood()
        #expect(store.problem != nil)
        #expect(files("Trash").isEmpty)
        #expect(files("map/Photos") == [a])
    }

    @Test func onlyUnsavedCopiesAreErased() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try self.store()
        let saved = try store.photos.add(picture("a.png")), unsaved = try store.photos.add(picture("b.png"))
        store.update { $0.places = [place(store, photos: [saved])] }
        store.removeUnused([saved, unsaved])
        #expect(files("map/Photos") == [saved])
        #expect(files("Trash").isEmpty)
    }

    @Test func aBackupBringsItsPicturesToAnotherMac() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let old = try self.store("old"), new = try self.store("new"), file = root.appending(path: "Backup.travelmap")
        let a = try old.photos.add(picture("a.png"))
        old.update { $0.places = [place(old, photos: [a])] }
        try old.backup().write(to: file, options: .atomic, originalContentsURL: nil)

        let b = try new.photos.add(picture("b.png"))
        new.update { $0.places = [place(new, photos: [b])] }
        try new.restore(Backup(contentsOf: file))
        #expect(new.data == old.data)
        new.finishForGood()
        #expect(files("new/Photos") == [a])
        #expect(files("Trash") == [b])
        #expect(try Data(contentsOf: new.photos.url(for: a)) == Data(contentsOf: old.photos.url(for: a)))
    }

    @Test func plainBackupsFromBeforeStillRestore() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try self.store(), file = root.appending(path: "old backup.json")
        store.update { $0.places = [place(store, photos: ["gone 12345678.jpg"])] }
        try store.contents().write(to: file)
        try store.restore(Backup(contentsOf: file))
        #expect(store.data.places.count == 1)
        // A picture that isn't anywhere is dropped rather than shown as a blank.
        #expect(store.data.places[0].photos.isEmpty)
    }

    @Test func namesFromAFileCannotReachOutsideTheFolder() throws {
        var data = TravelData.starter
        data.places = [Place(stateCode: "UT", typeID: data.types[0].id, name: "", latitude: 38, longitude: -109,
                             photos: ["../travel.json", "/etc/hosts", ".hidden", "", "fine 12345678.jpg"])]
        #expect(try TravelStore.read(JSONEncoder().encode(data)).places[0].photos == ["fine 12345678.jpg"])
    }

    @Test func summariesCountPhotos() {
        var data = TravelData.starter
        data.places = [Place(stateCode: "UT", typeID: data.types[0].id, name: "", latitude: 38, longitude: -109)]
        #expect(data.travelSummary == "1 state and 1 place")
        data.places[0].photos = ["a.jpg", "b.jpg"]
        #expect(data.travelSummary == "1 state, 1 place and 2 photos")
        #expect(data.summary == "1 state, 1 place, 2 photos and 4 visit types")
    }
}
