import Foundation

/// One entry in the ranking list, such as "Camped". Its rank is its position in `TravelData.types`.
struct StayType: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var name: String
    var colorHex: String
    /// The symbol of a `StayIcon`.
    var icon: String

    /// Without a known icon, the name suggests one.
    init(id: UUID = UUID(), name: String, colorHex: String, icon: String? = nil) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.icon = icon.flatMap { StayIcon.isKnown($0) ? $0 : nil } ?? StayIcon.suggested(for: name)
    }

    /// Maps saved before types had icons have none to read.
    init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(id: saved.decode(UUID.self, forKey: .id), name: saved.decode(String.self, forKey: .name),
                      colorHex: saved.decode(String.self, forKey: .colorHex), icon: saved.decodeIfPresent(String.self, forKey: .icon))
    }
}

/// A pin: somewhere stayed inside a state.
struct Place: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var stateCode: String
    var typeID: UUID
    var name: String
    var latitude: Double
    var longitude: Double
    var arrival: CalendarDay?
    var departure: CalendarDay?
    var notes: String = ""
    /// Names of its pictures in `PhotoFiles`.
    var photos: [String] = []

    /// Stands in for the visit type of a new place until one is chosen.
    static let noType = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
}

extension Place {
    /// Maps saved before places had pictures have none to read.
    init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        id = try saved.decode(UUID.self, forKey: .id)
        stateCode = try saved.decode(String.self, forKey: .stateCode)
        typeID = try saved.decode(UUID.self, forKey: .typeID)
        name = try saved.decode(String.self, forKey: .name)
        latitude = try saved.decode(Double.self, forKey: .latitude)
        longitude = try saved.decode(Double.self, forKey: .longitude)
        arrival = try saved.decodeIfPresent(CalendarDay.self, forKey: .arrival)
        departure = try saved.decodeIfPresent(CalendarDay.self, forKey: .departure)
        notes = try saved.decode(String.self, forKey: .notes)
        photos = (try saved.decodeIfPresent([String].self, forKey: .photos) ?? []).filter(PhotoFiles.isSafe)
    }
}

struct TravelData: Codable, Equatable, Sendable {
    /// Highest rank first.
    var types: [StayType]
    /// Types checked by hand for a whole state, keyed by state code. Marks that come from pins are not stored here.
    var manualMarks: [String: Set<UUID>] = [:]
    var places: [Place] = []
    var trips: [Trip] = []
    /// Where trips start unless they say otherwise.
    var home: StartPoint?

    /// The first four stay distinct for color-blind readers on both light and dark backgrounds.
    static let palette = ["C2410C", "0F9D8A", "2F66C8", "C58F1C", "7C3AED", "BE185D", "4D7C0F", "92603A", "64748B", "0E7490"]

    static var starter: TravelData {
        TravelData(types: [
            StayType(name: "Boondocked", colorHex: palette[0]),
            StayType(name: "Camped", colorHex: palette[1]),
            StayType(name: "Stayed in a hotel", colorHex: palette[2]),
            StayType(name: "Driven through", colorHex: palette[3]),
        ])
    }

    // MARK: Reading

    func type(_ id: UUID) -> StayType? { types.first { $0.id == id } }

    func places(in state: String) -> [Place] { places.filter { $0.stateCode == state } }

    func pinnedTypes(in state: String) -> Set<UUID> { Set(places(in: state).map(\.typeID)) }

    /// Everything recorded for a state: hand checks plus whatever its pins imply.
    func marks(in state: String) -> Set<UUID> {
        (manualMarks[state] ?? []).union(pinnedTypes(in: state))
    }

    /// The highest-ranked type recorded for a state, which decides its color.
    func topType(in state: String) -> StayType? {
        let marks = marks(in: state)
        return types.first { marks.contains($0.id) }
    }

    func isInUse(_ type: UUID) -> Bool {
        places.contains { $0.typeID == type } || manualMarks.values.contains { $0.contains(type) }
    }

    /// States with anything recorded, by hand or by pin.
    var markedStates: Set<String> { Set(manualMarks.keys).union(places.map(\.stateCode)) }

    var photoNames: Set<String> { Set(places.flatMap(\.photos)) }

    /// "9 states, 1 place and 6 visit types", with photos counted when there are any.
    var summary: String { Self.list(travels + [Self.count(types.count, "visit type")]) }

    /// "9 states and 1 place"
    var travelSummary: String { Self.list(travels) }

    private var travels: [String] {
        [Self.count(markedStates.count, "state"), Self.count(places.count, "place")]
            + (photoNames.isEmpty ? [] : [Self.count(photoNames.count, "photo")])
            + (trips.isEmpty ? [] : [Self.count(trips.count, "trip")])
    }

    private static func list(_ items: [String]) -> String {
        "\(items.dropLast().joined(separator: ", ")) and \(items.last ?? "")"
    }

    private static func count(_ n: Int, _ thing: String) -> String { "\(n) \(thing)\(n == 1 ? "" : "s")" }

    // MARK: Changing

    /// Forgets every state, place and trip. Home stays, and so do the visit types and their ranking.
    mutating func clearTravels() {
        manualMarks = [:]
        places = []
        trips = []
    }

    mutating func setMark(_ type: UUID, in state: String, to on: Bool) {
        var marks = manualMarks[state] ?? []
        if on { marks.insert(type) } else { marks.remove(type) }
        manualMarks[state] = marks.isEmpty ? nil : marks
    }

    mutating func rename(_ type: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let i = types.firstIndex(where: { $0.id == type }) else { return }
        // A new type's icon waits for its first real name.
        if types[i].name == Self.newTypeName, types[i].icon == StayIcon.fallback { types[i].icon = StayIcon.suggested(for: trimmed) }
        types[i].name = trimmed
    }

    mutating func setColor(_ hex: String, for type: UUID) {
        guard let i = types.firstIndex(where: { $0.id == type }) else { return }
        types[i].colorHex = hex
    }

    mutating func setIcon(_ symbol: String, for type: UUID) {
        guard StayIcon.isKnown(symbol), let i = types.firstIndex(where: { $0.id == type }) else { return }
        types[i].icon = symbol
    }

    private static let newTypeName = "New type"

    /// Adds a type at the bottom of the ranking and returns its id.
    @discardableResult
    mutating func addType(name: String = Self.newTypeName) -> UUID {
        let used = Set(types.map(\.colorHex))
        let color = Self.palette.first { !used.contains($0) } ?? Self.palette[types.count % Self.palette.count]
        let type = StayType(name: name, colorHex: color)
        types.append(type)
        return type.id
    }

    /// Deletes a type. One that is in use needs somewhere for its places and states to go;
    /// without that, or when it is the only type left, nothing changes and this returns false.
    @discardableResult
    mutating func deleteType(_ type: UUID, movingTo target: UUID?) -> Bool {
        guard types.count > 1, types.contains(where: { $0.id == type }) else { return false }
        if isInUse(type) {
            guard let target, target != type, types.contains(where: { $0.id == target }) else { return false }
            for i in places.indices where places[i].typeID == type { places[i].typeID = target }
            for (state, marks) in manualMarks where marks.contains(type) {
                manualMarks[state] = marks.subtracting([type]).union([target])
            }
        }
        // Stops still ahead can go without one until they're reached.
        for i in trips.indices {
            for j in trips[i].stops.indices where trips[i].stops[j].typeID == type { trips[i].stops[j].typeID = target }
            for j in trips[i].maybe.indices where trips[i].maybe[j].typeID == type { trips[i].maybe[j].typeID = target }
        }
        types.removeAll { $0.id == type }
        return true
    }
}

extension TravelData {
    /// Maps saved before there were trips have none to read.
    init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(types: saved.decode([StayType].self, forKey: .types), manualMarks: saved.decode([String: Set<UUID>].self, forKey: .manualMarks),
                      places: saved.decode([Place].self, forKey: .places), trips: saved.decodeIfPresent([Trip].self, forKey: .trips) ?? [],
                      home: saved.decodeIfPresent(StartPoint.self, forKey: .home))
        dropLostStops()
    }
}
