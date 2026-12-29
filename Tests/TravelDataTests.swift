import Foundation
import SwiftUI
import Testing

private func place(_ state: String, _ type: UUID, name: String = "") -> Place {
    Place(stateCode: state, typeID: type, name: name, latitude: 38, longitude: -109)
}

struct TravelDataTests {
    let data = TravelData.starter
    var boondocked: UUID { data.types[0].id }
    var camped: UUID { data.types[1].id }
    var hotel: UUID { data.types[2].id }
    var drove: UUID { data.types[3].id }

    @Test func startsWithTheAgreedRanking() {
        #expect(data.types.map(\.name) == ["Boondocked", "Camped", "Stayed in a hotel", "Driven through"])
        #expect(data.topType(in: "UT") == nil)
    }

    @Test func highestRankedStayWins() {
        var d = data
        d.setMark(drove, in: "UT", to: true)
        #expect(d.topType(in: "UT")?.id == drove)
        d.places.append(place("UT", boondocked))
        #expect(d.topType(in: "UT")?.id == boondocked)
        #expect(d.topType(in: "NV") == nil)
    }

    @Test func reorderingTheRankingChangesTheWinner() {
        var d = data
        d.setMark(drove, in: "UT", to: true)
        d.setMark(camped, in: "UT", to: true)
        #expect(d.topType(in: "UT")?.id == camped)
        d.types.move(fromOffsets: IndexSet(integer: 3), toOffset: 0)
        #expect(d.topType(in: "UT")?.id == drove)
    }

    @Test func deletingAPinRemovesItsMarkButKeepsHandChecks() {
        var d = data
        let pin = place("UT", camped)
        d.places.append(pin)
        #expect(d.marks(in: "UT") == [camped])
        d.places.removeAll { $0.id == pin.id }
        #expect(d.marks(in: "UT").isEmpty)

        d.setMark(camped, in: "UT", to: true)
        d.places.append(pin)
        d.places.removeAll { $0.id == pin.id }
        #expect(d.marks(in: "UT") == [camped])
    }

    @Test func deletingAUsedTypeMovesEverythingOver() {
        var d = data
        d.places.append(place("UT", hotel, name: "Motel"))
        d.setMark(hotel, in: "NV", to: true)
        #expect(d.isInUse(hotel))
        let withoutTarget = d.deleteType(hotel, movingTo: nil)
        #expect(!withoutTarget)
        #expect(d.types.count == 4)
        let withTarget = d.deleteType(hotel, movingTo: camped)
        #expect(withTarget)
        #expect(d.types.count == 3)
        #expect(d.places.map(\.name) == ["Motel"])
        #expect(d.topType(in: "UT")?.id == camped)
        #expect(d.topType(in: "NV")?.id == camped)
    }

    @Test func unusedTypeDeletesDirectlyAndTheLastOneStays() {
        var d = data
        for type in data.types.dropLast() { d.deleteType(type.id, movingTo: nil) }
        #expect(d.types.map(\.id) == [drove])
        let deletedLast = d.deleteType(drove, movingTo: nil)
        #expect(!deletedLast)
        #expect(d.types.count == 1)
    }

    @Test func blankRenameIsIgnored() {
        var d = data
        d.rename(camped, to: "   ")
        #expect(d.types[1].name == "Camped")
        d.rename(camped, to: "  Tent camping ")
        #expect(d.types[1].name == "Tent camping")
    }

    @Test func newTypeGoesToTheBottomWithAnUnusedColor() {
        var d = data
        let id = d.addType()
        #expect(d.types.last?.id == id)
        #expect(!data.types.map(\.colorHex).contains(d.types.last!.colorHex))
    }

    @Test func clearingTravelsKeepsTypesAndRanking() {
        var data = TravelData.starter
        let lived = data.addType(name: "Lived")
        data.types.move(fromOffsets: IndexSet(integer: 4), toOffset: 0)
        data.setMark(lived, in: "PA", to: true)
        data.setMark(data.types[1].id, in: "UT", to: true)
        data.places.append(Place(stateCode: "UT", typeID: lived, name: "", latitude: 38.6, longitude: -109.5))
        #expect(data.summary == "2 states, 1 place and 5 visit types")
        let types = data.types
        data.clearTravels()
        #expect(data.types == types)
        #expect(data.markedStates.isEmpty)
        #expect(data.places.isEmpty)
    }

    @Test func spreadsheetListsPlacesAndMarkedStates() {
        var data = TravelData.starter
        let (boondocked, camped, driven) = (data.types[0].id, data.types[1].id, data.types[3].id)
        data.setMark(driven, in: "UT", to: true)
        data.setMark(camped, in: "UT", to: true)
        data.setMark(driven, in: "OH", to: true)
        data.places = [
            Place(stateCode: "UT", typeID: camped, name: "Kayenta, Loop B", latitude: 38.4862, longitude: -109.7405,
                  arrival: CalendarDay(year: 2025, month: 6, day: 15), departure: CalendarDay(year: 2025, month: 6, day: 17), notes: "Said \"wow\"\nTwice"),
            Place(stateCode: "AZ", typeID: boondocked, name: "Café Flats", latitude: 35, longitude: -111),
        ]
        let file = data.spreadsheet()
        // Checked as bytes, because reading text back can silently drop the Unicode mark.
        #expect(Array(file.prefix(3)) == [0xEF, 0xBB, 0xBF])
        #expect(String(decoding: file.dropFirst(3), as: UTF8.self) == [
            "State,Visit type,Place,Arrived,Left,Latitude,Longitude,Notes",
            "Arizona,Boondocked,Café Flats,,,35.00000,-111.00000,",
            "Ohio,Driven through,,,,,,",
            "Utah,Camped,\"Kayenta, Loop B\",2025-06-15,2025-06-17,38.48620,-109.74050,\"Said \"\"wow\"\"\nTwice\"",
            "Utah,Driven through,,,,,,",
        ].joined(separator: "\r\n") + "\r\n")
    }
}
