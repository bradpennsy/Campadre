import Foundation
import Testing

@MainActor
struct TravelStoreTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "TravelMapTests-\(UUID().uuidString)")
    var file: URL { folder.appending(path: "travel.json") }

    @Test func changesSurviveReopening() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = TravelStore(folder: folder)
        let camped = store.data.types[1].id
        let arrival = CalendarDay(year: 2025, month: 6, day: 15)
        store.update {
            $0.setMark(camped, in: "UT", to: true)
            $0.places.append(Place(stateCode: "CO", typeID: camped, name: "Lake “Isabelle”", latitude: 40.07,
                                   longitude: -105.6, arrival: arrival, departure: nil, notes: "Windy\nCold"))
        }
        let reopened = TravelStore(folder: folder)
        #expect(reopened.data == store.data)
        #expect(reopened.data.places.first?.arrival == arrival)
        #expect(reopened.problem == nil)
    }

    @Test func damagedFileIsSetAsideNotOverwritten() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("{ half a file".utf8).write(to: file)
        let store = TravelStore(folder: folder)
        #expect(store.problem != nil)
        #expect(store.data.types.count == 4)
        store.update { $0.setMark($0.types[0].id, in: "UT", to: true) }
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        let aside = try #require(names.first { $0.hasPrefix("travel-damaged") })
        #expect(try String(contentsOf: folder.appending(path: aside), encoding: .utf8) == "{ half a file")
        #expect(TravelStore(folder: folder).data.marks(in: "UT").count == 1)
    }

    @Test func failedSaveIsReported() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        // A plain file where the folder should be makes every save fail.
        try Data().write(to: folder)
        let store = TravelStore(folder: folder)
        store.update { $0.setMark($0.types[0].id, in: "UT", to: true) }
        #expect(store.problem != nil)
    }

    @Test func backupRestoresEverything() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = TravelStore(folder: folder)
        store.update {
            let lived = $0.addType(name: "Lived")
            $0.setMark(lived, in: "PA", to: true)
            $0.places.append(Place(stateCode: "UT", typeID: lived, name: "Moab", latitude: 38.57, longitude: -109.55, notes: "Red rock"))
        }
        let before = store.data
        let backup = try store.contents()
        store.update { $0 = .starter }
        #expect(TravelStore(folder: folder).data.places.isEmpty)

        let restored = try TravelStore.read(backup)
        store.update { $0 = restored }
        #expect(store.data == before)
        #expect(TravelStore(folder: folder).data == before)
    }

    @Test(arguments: ["", "not json", "{}", "[1, 2]", #"{"types": [], "manualMarks": {}, "places": []}"#])
    func otherFilesAreNotAcceptedAsBackups(contents: String) {
        #expect(throws: (any Error).self) { try TravelStore.read(Data(contents.utf8)) }
    }
}
