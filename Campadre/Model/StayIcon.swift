import Foundation

/// An icon a visit type can have, named after Apple's SF Symbols.
struct StayIcon: Identifiable, Sendable {
    let symbol: String
    let name: String

    var id: String { symbol }

    static let all: [StayIcon] = [
        ("house.fill", "House"), ("bed.double.fill", "Bed"), ("building.2.fill", "Buildings"), ("house.lodge.fill", "Cabin"),
        ("person.2.fill", "People"), ("heart.fill", "Heart"), ("star.fill", "Star"),
        ("tent.fill", "Tent"), ("tent.2.fill", "Two tents"), ("flame.fill", "Campfire"), ("moon.stars.fill", "Night sky"),
        ("tree.fill", "Tree"), ("mountain.2.fill", "Mountains"), ("figure.hiking", "Hiker"),
        ("car.fill", "Car"), ("bus.fill", "Bus"), ("truck.box.fill", "Truck"), ("bicycle", "Bicycle"),
        ("airplane", "Airplane"), ("tram.fill", "Train"), ("ferry.fill", "Boat"),
        ("powerplug.fill", "Power plug"), ("drop.fill", "Water"), ("fuelpump.fill", "Fuel pump"), ("parkingsign", "Parking"),
        ("signpost.right.fill", "Signpost"), ("flag.fill", "Flag"), ("camera.fill", "Camera"),
        ("beach.umbrella.fill", "Beach"), ("fish.fill", "Fish"), ("water.waves", "Waves"), ("sun.max.fill", "Sun"),
        ("snowflake", "Snowflake"), ("fork.knife", "Food"), ("binoculars.fill", "Binoculars"),
    ].map { StayIcon(symbol: $0.0, name: $0.1) }

    static let fallback = "star.fill"

    static func isKnown(_ symbol: String) -> Bool { all.contains { $0.symbol == symbol } }

    /// An icon that suits a type's name. The first rule whose every word starts a word in the name wins.
    static func suggested(for name: String) -> String {
        let words = name.lowercased().split { !$0.isLetter }
        return rules.first { rule in rule.words.allSatisfy { start in words.contains { $0.hasPrefix(start) } } }?.symbol ?? fallback
    }

    private static let rules: [(words: [String], symbol: String)] = [
        (["boondock"], "moon.stars.fill"), (["dispersed"], "moon.stars.fill"), (["dry", "camp"], "flame.fill"), (["camp"], "tent.fill"),
        (["hotel"], "bed.double.fill"), (["motel"], "bed.double.fill"), (["cabin"], "house.lodge.fill"), (["lodge"], "house.lodge.fill"),
        (["lived"], "house.fill"), (["home"], "house.fill"), (["family"], "person.2.fill"), (["friend"], "person.2.fill"),
        (["driv"], "car.fill"), (["drove"], "car.fill"), (["flown"], "airplane"), (["flew"], "airplane"), (["airport"], "airplane"),
        (["hik"], "figure.hiking"), (["train"], "tram.fill"), (["boat"], "ferry.fill"), (["cruise"], "ferry.fill"),
        (["fish"], "fish.fill"), (["beach"], "beach.umbrella.fill"), (["park"], "tree.fill"),
    ]
}
