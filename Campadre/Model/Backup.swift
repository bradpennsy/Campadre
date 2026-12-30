import Foundation
import UniformTypeIdentifiers

/// A saved map and its pictures, together in one file.
struct Backup {
    /// A folder that Finder shows as a single file.
    static let type = UTType(exportedAs: "com.bradpennsy.campadre.backup", conformingTo: .package)

    static let historyName = "travel.json"
    static let photosName = "Photos"

    var data: TravelData
    /// Where the backup's pictures are. Nil for the plain files made before maps had pictures.
    var photosFolder: URL?

    init(contentsOf url: URL) throws {
        var isFolder: ObjCBool = false
        FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder)
        data = try TravelStore.read(Data(contentsOf: isFolder.boolValue ? url.appending(path: Self.historyName) : url))
        photosFolder = isFolder.boolValue ? url.appending(path: Self.photosName, directoryHint: .isDirectory) : nil
    }
}

extension TravelStore {
    /// Everything on the map, ready to be written as one file.
    func backup() throws -> FileWrapper {
        var pictures: [String: FileWrapper] = [:]
        for name in data.photoNames where photos.exists(name) {
            pictures[name] = try FileWrapper(url: photos.url(for: name))
        }
        return FileWrapper(directoryWithFileWrappers: [
            Backup.historyName: FileWrapper(regularFileWithContents: try contents()),
            Backup.photosName: FileWrapper(directoryWithFileWrappers: pictures),
        ])
    }

    /// Replaces the map with a backup. If its pictures can't all be copied in, nothing changes.
    func restore(_ backup: Backup) throws {
        var copied: [String] = []
        if let from = backup.photosFolder {
            do {
                try FileManager.default.createDirectory(at: photos.folder, withIntermediateDirectories: true)
                for name in backup.data.photoNames where !photos.exists(name) {
                    let picture = from.appending(path: name, directoryHint: .notDirectory)
                    guard FileManager.default.fileExists(atPath: picture.path) else { continue }
                    try FileManager.default.copyItem(at: picture, to: photos.url(for: name))
                    copied.append(name)
                }
            } catch {
                copied.forEach(photos.remove)
                throw error
            }
        }
        var restored = backup.data
        for i in restored.places.indices { restored.places[i].photos.removeAll { !photos.exists($0) } }
        // One from before home was set shouldn't take it away.
        restored.home = restored.home ?? data.home
        update("Restore Backup") { $0 = restored }
    }
}
