import Foundation

extension TravelData {
    /// The history as a spreadsheet: a row for each place, and one for each type a state has without a place.
    /// States run alphabetically, and types in ranking order within each.
    func spreadsheet() -> Data {
        var rows = [["State", "Visit type", "Place", "Arrived", "Left", "Latitude", "Longitude", "Notes"]]
        let states = markedStates.map { (code: $0, name: StateAtlas.shared[$0]?.name ?? $0) }.sorted { $0.name < $1.name }
        for state in states {
            let pinned = places(in: state.code)
            for type in types {
                let stays = pinned.filter { $0.typeID == type.id }.sorted { ($0.arrival?.date ?? .distantFuture) < ($1.arrival?.date ?? .distantFuture) }
                rows += stays.map {
                    [state.name, type.name, $0.name, $0.arrival?.text ?? "", $0.departure?.text ?? "",
                     String(format: "%.5f", $0.latitude), String(format: "%.5f", $0.longitude), $0.notes]
                }
                if stays.isEmpty, marks(in: state.code).contains(type.id) {
                    rows.append([state.name, type.name, "", "", "", "", "", ""])
                }
            }
        }
        let text = rows.map { $0.map(Self.cell).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
        // The leading mark tells Excel the text is Unicode, so accents and curly quotes come out right.
        return Data(("\u{FEFF}" + text).utf8)
    }

    private static func cell(_ text: String) -> String {
        guard text.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return text }
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
