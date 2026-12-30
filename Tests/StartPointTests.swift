import Foundation
import Testing

private func day(_ month: Int, _ day: Int) -> CalendarDay { CalendarDay(year: 2027, month: month, day: day) }

struct StartPointTests {
    let house = StartPoint(name: "12 Elm St", address: "12 Elm St, Springfield, MO 65802", latitude: 37.2, longitude: -93.3)
    let cabin = StartPoint(name: "The Cabin", address: "Branson, MO", latitude: 36.6, longitude: -93.2)
    var data = TravelData.starter

    init() {
        let stop = Stop(stateCode: "AR", name: "Hot Springs", latitude: 34.5, longitude: -93, nights: 3)
        data.trips = [Trip(name: "Spring", start: day(4, 3), stops: [stop]), Trip(name: "Fall", start: day(9, 3), stops: [stop])]
    }

    @Test mutating func tripsStartFromHomeUnlessTheySayOtherwise() {
        #expect(data.startPoint(of: data.trips[0]) == nil)
        data.setHome(house, today: day(4, 4))
        #expect(data.trips.map(data.startPoint) == [house, house])
        data.trips[1].origin = .place(cabin)
        #expect(data.trips.map(data.startPoint) == [house, cabin])
        data.trips[0].origin = .firstStop
        #expect(data.startPoint(of: data.trips[0]) == nil)
    }

    @Test mutating func movingLeavesTripsThatAreOverAlone() {
        data.setHome(house, today: day(3, 1))
        data.setHome(cabin, today: day(4, 6))
        #expect(data.trips.map(data.startPoint) == [cabin, cabin])
        data.setHome(house, today: day(4, 7))
        #expect(data.trips.map(data.startPoint) == [cabin, house])
        data.setHome(nil, today: day(4, 7))
        #expect(data.trips.map(data.startPoint) == [cabin, nil])
    }

    @Test mutating func aTripThatBeginsAtHomeHasNoDriveToItsFirstStop() {
        data.setHome(house)
        (data.trips[0].stops[0].latitude, data.trips[0].stops[0].longitude) = (37.2005, -93.3005)
        #expect(data.startPoint(of: data.trips[0]) == nil)
        data.trips[0].stops = []
        #expect(data.startPoint(of: data.trips[0]) == house)
    }

    @Test mutating func survivesSavingAndOldMapsHaveNone() throws {
        data.setHome(house)
        data.trips[0].origin = .place(cabin)
        data.trips[1].origin = .firstStop
        let saved = try JSONEncoder().encode(data)
        #expect(try TravelStore.read(saved) == data)
        var old = try #require(JSONSerialization.jsonObject(with: saved) as? [String: Any])
        old["home"] = nil
        old["trips"] = (old["trips"] as? [[String: Any]])?.map { $0.filter { $0.key != "origin" } }
        let read = try TravelStore.read(JSONSerialization.data(withJSONObject: old))
        #expect(read.home == nil && read.trips.map(\.origin) == [nil, nil])
    }

    @Test mutating func clearingTheMapKeepsHome() {
        data.setHome(house)
        data.clearTravels()
        #expect(data.home == house && data.trips.isEmpty)
        #expect(!String(decoding: data.spreadsheet(), as: UTF8.self).contains("Elm"))
    }

    @MainActor @Test func aBackupFromBeforeHomeWasSetKeepsIt() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "CampadreHomeTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = TravelStore(folder: folder, photos: PhotoFiles(folder: folder.appending(path: "Photos")) { _ in })
        let backup = folder.appending(path: "old.campadre"), later = folder.appending(path: "new.campadre")
        try store.backup().write(to: backup, originalContentsURL: nil)
        store.update { $0.setHome(house) }
        try store.backup().write(to: later, originalContentsURL: nil)
        try store.restore(Backup(contentsOf: backup))
        #expect(store.data.home == house)
        store.update { $0.setHome(cabin) }
        try store.restore(Backup(contentsOf: later))
        #expect(store.data.home == house)
    }

    @Test func namesAreNotRepeatedInFrontOfTheirAddress() {
        #expect(house.label == "12 Elm St, Springfield, MO 65802" && cabin.label == "The Cabin, Branson, MO")
    }
}
