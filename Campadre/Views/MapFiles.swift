import SwiftUI
import UniformTypeIdentifiers

/// Backing up, restoring, exporting and clearing the map, from Settings or the File menu.
@MainActor @Observable
final class MapFiles {
    let store: TravelStore

    fileprivate var saving: SavedFile?
    fileprivate var choosingBackup = false
    fileprivate var question: Question?
    /// Kept apart from `question`, whose alert clears it on closing and would take this along.
    fileprivate var restoreFailure: String?

    init(store: TravelStore) { self.store = store }

    var isMapEmpty: Bool { store.data.markedStates.isEmpty && store.data.trips.isEmpty }

    /// Spreadsheets only have places visited.
    var canExport: Bool { !store.data.markedStates.isEmpty }

    /// Today here, not in UTC, which is already tomorrow by evening.
    private static var today: String { Date.now.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day()) }

    func backUp() {
        do {
            saving = SavedFile(contents: try store.backup(), type: Backup.type, name: "Campadre backup \(Self.today)")
        } catch {
            question = .failed("The backup couldn't be made. \(error.localizedDescription)")
        }
    }

    func restore() { choosingBackup = true }

    func export() {
        saving = SavedFile(contents: FileWrapper(regularFileWithContents: store.data.spreadsheet()), type: .commaSeparatedText, name: "Campadre \(Self.today)")
    }

    func clearMap() { question = .clearMap }

    func clearEverything() { question = .clearEverything }

    fileprivate func carryOut(_ question: Question) {
        switch question {
        case .clearMap: store.update("Clear Map") { $0.clearTravels() }
        case .clearEverything: store.update("Clear Everything") { $0 = .starter }
        case .restore(let backup):
            do {
                try store.restore(backup)
            } catch {
                restoreFailure = "Its photos couldn't be copied, so your map hasn't changed. \(error.localizedDescription)"
            }
        case .failed: break
        }
    }

    /// What to ask once a file has been picked to restore from.
    static func question(for picked: Result<URL, Error>) -> Question {
        do {
            let url = try picked.get()
            guard let backup = try? Backup(contentsOf: url) else {
                return .failed("“\(url.lastPathComponent)” isn't a Campadre backup. Your map hasn't changed.")
            }
            return .restore(backup)
        } catch {
            return .failed("That file couldn't be opened. \(error.localizedDescription)")
        }
    }

    enum Question {
        case clearMap, clearEverything
        case restore(Backup)
        case failed(String)

        var title: String {
            switch self {
            case .clearMap: "Clear your map?"
            case .clearEverything: "Clear everything?"
            case .restore: "Replace your map with this backup?"
            case .failed: "Something went wrong"
            }
        }

        /// The button that goes ahead, or nil when there is nothing to decide.
        var action: String? {
            switch self {
            case .clearMap: "Clear Map"
            case .clearEverything: "Clear Everything"
            case .restore: "Replace"
            case .failed: nil
            }
        }

        func message(now: TravelData) -> String {
            let undo = "If you change your mind, choose Undo from the Edit menu before you quit Campadre. After that, only a backup can bring it back."
            return switch self {
            case .clearMap: "This removes \(now.travelSummary). Your visit types and their order stay\(now.home == nil ? "" : ", and so does your home address"). \(undo)"
            case .clearEverything: "This removes \(now.summary)\(now.home == nil ? "" : ", and your home address"). You'll start over with the original four types. \(undo)"
            case .restore(let backup): "The backup has \(backup.data.summary). It will replace what's on your map now: \(now.summary). \(undo)"
            case .failed(let reason): reason
            }
        }
    }
}

extension View {
    /// Shows the file windows and questions that `files` asks for.
    func fileWindows(for files: MapFiles) -> some View { modifier(FileWindows(files: files)) }
}

private struct FileWindows: ViewModifier {
    @Bindable var files: MapFiles

    func body(content: Content) -> some View {
        content
            // One exporter for both kinds of file, because a view can only have one.
            .fileExporter(isPresented: Binding(get: { files.saving != nil }, set: { if !$0 { files.saving = nil } }), document: files.saving,
                          contentType: files.saving?.type ?? Backup.type, defaultFilename: files.saving?.name) { result in
                if case .failure(let error) = result { files.question = .failed("The file couldn't be saved. \(error.localizedDescription)") }
            }
            .fileImporter(isPresented: $files.choosingBackup, allowedContentTypes: [Backup.type, .json]) { result in
                files.question = MapFiles.question(for: result)
            }
            .alert(files.question?.title ?? "", isPresented: Binding(get: { files.question != nil }, set: { if !$0 { files.question = nil } }),
                   presenting: files.question) { question in
                if let action = question.action {
                    Button("Cancel", role: .cancel) {}
                    Button(action, role: .destructive) { files.carryOut(question) }
                } else {
                    Button("OK") {}
                }
            } message: { question in
                Text(question.message(now: files.store.data))
            }
            .alert("The backup wasn't restored", isPresented: Binding(get: { files.restoreFailure != nil }, set: { if !$0 { files.restoreFailure = nil } })) {
                Button("OK") {}
            } message: {
                Text(files.restoreFailure ?? "")
            }
    }
}

private struct SavedFile: FileDocument {
    static let readableContentTypes: [UTType] = [Backup.type, .commaSeparatedText]
    // Built once for the save panel and never changed after.
    nonisolated(unsafe) let contents: FileWrapper
    let type: UTType
    let name: String

    init(contents: FileWrapper, type: UTType, name: String) {
        self.contents = contents
        self.type = type
        self.name = name
    }

    init(configuration: ReadConfiguration) throws {
        self.init(contents: configuration.file, type: configuration.contentType, name: "")
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        contents
    }
}
