import MapKit

/// A row in the search results. Nationwide rows are only names until one is picked.
struct PlaceSuggestion: Identifiable {
    enum Source {
        case place(FoundPlace)
        case completion(MKLocalSearchCompletion)
    }

    let id = UUID()
    let name: String
    let detail: String
    let source: Source

    init(_ place: FoundPlace) {
        (name, detail, source) = (place.name, PlaceFinder.withoutCountry(place.address), .place(place))
    }

    init(_ completion: MKLocalSearchCompletion) {
        (name, detail, source) = (completion.title, PlaceFinder.withoutCountry(completion.subtitle), .completion(completion))
    }
}

extension PlaceFinder {
    /// Rows for what's typed so far. Apple's suggestions handle half-typed and common names ("Springfield") far better
    /// than its search does, while search is better at kinds of places ("campground"), so a state uses both.
    /// Nationwide, search only steps in when there are no suggestions.
    @MainActor
    static func suggestions(matching text: String, in state: USState?, near area: MKCoordinateRegion? = nil) async throws -> [PlaceSuggestion] {
        if let area {
            async let search = places(matching: text, near: area)
            let anywhere = await completions(for: text, near: area).filter { isInUS($0.title, $0.subtitle) }.map { PlaceSuggestion($0) }
            do {
                return ranked(near: try await search.map { PlaceSuggestion($0) }, anywhere: anywhere, typed: text)
            } catch {
                // On a slow connection one can time out while the other gets through.
                guard !anywhere.isEmpty else { throw error }
                return anywhere
            }
        }
        guard let state else {
            let suggested = await completions(for: text, near: country).filter { isInUS($0.title, $0.subtitle) }
            try Task.checkCancellation()
            guard suggested.isEmpty else { return suggested.map { PlaceSuggestion($0) } }
            return try await places(matching: text, in: nil).map { PlaceSuggestion($0) }
        }
        async let search = places(matching: text, in: state)
        let completions = await completions(for: text, near: state.region)
        let inState = completions.filter { Self.state(of: $0.title, $0.subtitle)?.code == state.code }.map { PlaceSuggestion($0) }
        let searched: [PlaceSuggestion]
        do {
            searched = try await search.map { PlaceSuggestion($0) }
        } catch {
            // On a slow connection one can time out while the other gets through.
            guard !inState.isEmpty else { throw error }
            searched = []
        }
        let suggested = inState.filter { new in !searched.contains { $0.name == new.name } }
        // Names containing what was typed go first.
        let rows = searched + suggested
        return rows.filter { $0.name.localizedStandardContains(text) } + rows.filter { !$0.name.localizedStandardContains(text) }
    }

    /// Puts what's near the map first, except that a town whose name is being typed beats a shop nearby with that name in it.
    static func ranked(near: [PlaceSuggestion], anywhere: [PlaceSuggestion], typed: String) -> [PlaceSuggestion] {
        // Towns come as "Moab, UT" with nothing but the country under it.
        let towns = anywhere.filter { $0.detail.isEmpty && state(of: $0.name, "") != nil && $0.name.range(of: typed, options: [.anchored, .caseInsensitive]) != nil }.prefix(2)
        let close = near.filter { row in
            guard case .place(let place) = row.source else { return true }
            return !towns.contains { $0.name == "\(place.name), \(place.state.code)" }
        }
        let first = towns + close
        return first + anywhere.filter { new in !first.contains { $0.name == new.name } }
    }

    /// Empty when the suggestion service can't be reached: search covers for it, and reports real outages.
    @MainActor
    private static func completions(for text: String, near region: MKCoordinateRegion) async -> [MKLocalSearchCompletion] {
        (try? await Completer().completions(for: text, near: region)) ?? []
    }

    /// The exact spot for a picked row, or nil if it turns out not to be in a state.
    @MainActor
    static func place(for suggestion: PlaceSuggestion) async throws -> FoundPlace? {
        switch suggestion.source {
        case .place(let place): return place
        case .completion(let completion):
            let items = try await MKLocalSearch(request: MKLocalSearch.Request(completion: completion)).start().mapItems
            return items.lazy.compactMap { found($0, named: completion.title) }.first
        }
    }

    /// Whether a suggestion is somewhere in the US, going by its text, the only thing it comes with.
    /// States themselves don't count; they are listed separately.
    static func isInUS(_ title: String, _ subtitle: String) -> Bool {
        if StateAtlas.shared.states.contains(where: { $0.name == title }), subtitle.isEmpty || subtitle == us { return false }
        return state(of: title, subtitle) != nil || (title != us && parts(title, subtitle).last == us)
    }

    /// The state a suggestion's text ends with: "Moab, UT", or "Cody, WY 82414, United States".
    static func state(of title: String, _ subtitle: String) -> USState? {
        var parts = parts(title, subtitle)
        if parts.last == us { parts.removeLast() }
        let words = parts.last?.split(separator: " ") ?? []
        guard words.count == 1 || (words.count == 2 && words[1].first?.isNumber == true) else { return nil }
        return StateAtlas.shared[String(words[0])]
    }

    /// An address as shown in the results, which are all in the US. Apple also puts two spaces before some ZIP codes.
    static func withoutCountry(_ address: String) -> String {
        parts("", address).filter { $0 != us }.joined(separator: ", ").replacing("  ", with: " ")
    }

    private static let us = "United States"

    private static func parts(_ title: String, _ subtitle: String) -> [String] {
        "\(title),\(subtitle)".split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

/// Asks Apple's suggestion service once.
@MainActor
private final class Completer: NSObject, MKLocalSearchCompleterDelegate {
    private let completer = MKLocalSearchCompleter()
    private var waiting: CheckedContinuation<Void, Error>?

    func completions(for text: String, near region: MKCoordinateRegion) async throws -> [MKLocalSearchCompletion] {
        completer.delegate = self
        completer.region = region
        completer.resultTypes = [.address, .pointOfInterest, .physicalFeature]
        let timeout = Task {
            // Usually takes one or two, but on a weak signal it may never answer, and search is waiting to step in.
            try await Task.sleep(for: .seconds(4))
            finish(.failure(MKError(.serverFailure)))
        }
        defer { timeout.cancel() }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                waiting = continuation
                completer.queryFragment = text
            }
        } onCancel: {
            Task { @MainActor in self.finish(.failure(CancellationError())) }
        }
        return completer.results
    }

    private func finish(_ result: Result<Void, Error>) {
        waiting?.resume(with: result)
        waiting = nil
    }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        MainActor.assumeIsolated { finish(.success(())) }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        MainActor.assumeIsolated { finish(.failure(error)) }
    }
}
