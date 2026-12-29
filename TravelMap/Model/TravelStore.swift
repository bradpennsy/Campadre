import Foundation
import Observation

/// Holds the travel history and writes it to disk after every change.
@MainActor @Observable
final class TravelStore {
    private(set) var data: TravelData
    /// Something the person needs to know about their saved history, in plain words.
    var problem: String?
    /// Whether the latest changes have yet to reach the disk.
    private(set) var isUnsaved = false

    let photos: PhotoFiles
    let history = UndoHistory()
    /// Pictures no longer on the map. They stay until the app quits, in case the change is undone.
    @ObservationIgnored private var leftover: Set<String> = []

    /// A type's new name while it is being typed. It counts once `finishRename` is called.
    @ObservationIgnored var renaming: (type: UUID, name: String)?

    private let folder: URL
    private var fileURL: URL { folder.appending(path: "travel.json") }
    /// Off when an unreadable history is still sitting at `fileURL`, so it can't be overwritten.
    private var canSave = true

    /// `~/Library/Application Support/Travel Map`, unless launched with `-TravelDataFolder <path>` for a trial run.
    static var defaultFolder: URL {
        if let path = UserDefaults.standard.string(forKey: "TravelDataFolder") {
            return URL(filePath: path, directoryHint: .isDirectory)
        }
        return URL.applicationSupportDirectory.appending(path: "Travel Map", directoryHint: .isDirectory)
    }

    init(folder: URL, photos: PhotoFiles? = nil) {
        self.folder = folder
        self.photos = photos ?? PhotoFiles(folder: folder.appending(path: Backup.photosName, directoryHint: .isDirectory))
        data = .starter
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            data = try Self.read(Data(contentsOf: fileURL))
        } catch {
            setAsideUnreadableFile()
        }
    }

    /// Makes a change that can be undone. `action` names it in the Edit menu. Changes in a row with the same key are undone together.
    func update(_ action: String = "Change", merging key: String? = nil, _ change: (inout TravelData) -> Void) {
        var changed = data
        change(&changed)
        _ = replace(with: changed, action, merging: key)
    }

    private func replace(with changed: TravelData, _ action: String, merging key: String? = nil) -> Bool {
        guard changed != data else { return false }
        let before = data
        history.record(action, merging: key) { [weak self] in self?.replace(with: before, action) ?? false }
        leftover.formUnion(before.photoNames.subtracting(changed.photoNames))
        data = changed
        save()
        return true
    }

    /// Lets go of pictures that left the map, and with them the chance to undo. For quitting.
    func finishForGood() {
        // They only go once a map without them is safely on disk.
        guard canSave, !isUnsaved else { return }
        leftover.subtracting(data.photoNames).map(photos.url).forEach(photos.discard)
        leftover = []
        history.clear()
    }

    func finishRename() {
        guard let (type, name) = renaming else { return }
        renaming = nil
        update("Rename Visit Type") { $0.rename(type, to: name) }
    }

    /// Erases copies made for a place that was then not saved with them.
    func removeUnused(_ names: [String]) {
        let used = data.photoNames
        names.filter { !used.contains($0) && !leftover.contains($0) }.forEach(photos.remove)
    }

    /// The history as a file, for saving here or as a backup.
    func contents() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(data)
    }

    /// Reads a saved history or a backup. Throws if it isn't one.
    nonisolated static func read(_ contents: Data) throws -> TravelData {
        let loaded = try JSONDecoder().decode(TravelData.self, from: contents)
        guard !loaded.types.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        return loaded
    }

    func retrySaving() {
        if save() { problem = nil }
    }

    @discardableResult
    private func save() -> Bool {
        guard canSave else { return false }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try contents().write(to: fileURL, options: .atomic)
            isUnsaved = false
            return true
        } catch {
            isUnsaved = true
            problem = "Your last change couldn't be saved. \(error.localizedDescription)"
            return false
        }
    }

    private func setAsideUnreadableFile() {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        let aside = folder.appending(path: "travel-damaged-\(formatter.string(from: .now)).json")
        do {
            try FileManager.default.moveItem(at: fileURL, to: aside)
            problem = "Your saved travel history couldn't be read, so the map is starting empty. The old file was kept as “\(aside.lastPathComponent)” in \(folder.path)."
        } catch {
            canSave = false
            problem = "Your saved travel history couldn't be read. To protect it, changes won't be saved this time. The file is in \(folder.path)."
        }
    }
}
