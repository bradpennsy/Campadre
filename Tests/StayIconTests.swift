import AppKit
import Testing

@MainActor
struct StayIconTests {
    @Test func everyIconExistsAndIsListedOnce() {
        for icon in StayIcon.all { #expect(NSImage(systemSymbolName: icon.symbol, accessibilityDescription: nil) != nil, "\(icon.symbol)") }
        #expect(Set(StayIcon.all.map(\.symbol)).count == StayIcon.all.count)
        #expect(Set(StayIcon.all.map(\.name)).count == StayIcon.all.count)
        #expect(StayIcon.isKnown(StayIcon.fallback))
    }

    @Test(arguments: [
        ("Lived", "house.fill"), ("Camped (full hookups)", "tent.fill"), ("Dry Camped", "flame.fill"), ("Boondocked", "moon.stars.fill"),
        ("Stayed in a hotel", "bed.double.fill"), ("Driven through", "car.fill"), ("Visited family", "person.2.fill"),
        ("North Carolina trip", "star.fill"), ("", "star.fill"),
    ])
    func namesSuggestIcons(name: String, symbol: String) {
        #expect(StayIcon.suggested(for: name) == symbol)
        #expect(StayIcon.isKnown(symbol))
    }

    @Test func mapsSavedBeforeIconsStillOpen() throws {
        let old = """
        {"manualMarks":{"PA":["11111111-1111-1111-1111-111111111111"]},
         "places":[{"id":"33333333-3333-3333-3333-333333333333","stateCode":"OK","typeID":"22222222-2222-2222-2222-222222222222",
                    "name":"Lake","latitude":34.5,"longitude":-97,"notes":"Quiet"}],
         "types":[{"id":"11111111-1111-1111-1111-111111111111","name":"Lived","colorHex":"E0CB3A"},
                  {"id":"22222222-2222-2222-2222-222222222222","name":"Dry Camped","colorHex":"A67C4A"}]}
        """
        let data = try TravelStore.read(Data(old.utf8))
        #expect(data.types.map(\.icon) == ["house.fill", "flame.fill"])
        #expect(data.types.map(\.name) == ["Lived", "Dry Camped"])
        #expect(data.types.map(\.colorHex) == ["E0CB3A", "A67C4A"])
        #expect(data.topType(in: "PA")?.name == "Lived")
        #expect(data.places.first?.notes == "Quiet")
    }

    @Test func aChosenIconIsSavedAndAnUnknownOneIsReplaced() throws {
        var data = TravelData.starter
        data.setIcon("fish.fill", for: data.types[0].id)
        data.setIcon("not.an.icon", for: data.types[1].id)
        #expect(data.types[0].icon == "fish.fill")
        #expect(data.types[1].icon == "tent.fill")
        let saved = try JSONEncoder().encode(data)
        #expect(try TravelStore.read(saved) == data)
        let odd = String(decoding: saved, as: UTF8.self).replacingOccurrences(of: "fish.fill", with: "from.the.future")
        #expect(try TravelStore.read(Data(odd.utf8)).types[0].icon == "moon.stars.fill")
    }

    @Test func aNewTypeGetsItsIconWhenFirstNamed() {
        var data = TravelData.starter
        let id = data.addType()
        #expect(data.type(id)?.icon == StayIcon.fallback)
        data.rename(id, to: "Hiked")
        #expect(data.type(id)?.icon == "figure.hiking")
        // After that, renaming leaves the icon alone.
        data.rename(id, to: "Stayed in a cabin")
        #expect(data.type(id)?.icon == "figure.hiking")
    }
}
