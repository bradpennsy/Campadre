import Foundation
import ImageIO

/// The pictures attached to places. They are copies, kept beside the saved history, so the originals can move or go.
struct PhotoFiles: Sendable {
    struct NotAPicture: LocalizedError {
        let name: String
        var errorDescription: String? { "“\(name)” isn't a picture, so it wasn't added." }
    }

    let folder: URL
    /// Where a picture goes when it leaves the map: the Trash, so it can be got back.
    var discard: @Sendable (URL) -> Void = { try? FileManager.default.trashItem(at: $0, resultingItemURL: nil) }

    func url(for name: String) -> URL { folder.appending(path: name, directoryHint: .notDirectory) }

    func exists(_ name: String) -> Bool { FileManager.default.fileExists(atPath: url(for: name).path) }

    /// Copies a picture in and returns the name it is kept under: its own, plus enough to never clash.
    func add(_ original: URL) throws -> String {
        // Copying a link would keep only the link, which is no use once the picture it leads to is gone.
        let picture = original.resolvingSymlinksInPath()
        guard let source = CGImageSourceCreateWithURL(picture as CFURL, nil), CGImageSourceGetCount(source) > 0 else {
            throw NotAPicture(name: original.lastPathComponent)
        }
        let stem = original.deletingPathExtension().lastPathComponent.trimmingCharacters(in: CharacterSet(charactersIn: ". ")).prefix(60)
        let name = "\(stem.isEmpty ? "Photo" : String(stem)) \(UUID().uuidString.prefix(8)).\(picture.pathExtension)"
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: picture, to: url(for: name))
        return name
    }

    /// Erases a copy that was never saved to a place.
    func remove(_ name: String) { try? FileManager.default.removeItem(at: url(for: name)) }

    /// Whether a name read from a file stays inside the photos folder.
    static func isSafe(_ name: String) -> Bool {
        !name.isEmpty && !name.hasPrefix(".") && !name.contains("/") && !name.contains("\0")
    }
}
