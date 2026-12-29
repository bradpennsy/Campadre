import ImageIO
import PhotosUI
import QuickLook
import SwiftUI

/// The pictures attached to a pin: add, look at full size, remove.
struct PhotoSection: View {
    let names: [String]
    let photos: PhotoFiles
    /// Called with the kept name of each picture as it comes in, which may be after this view has gone.
    let attach: @MainActor (String) -> Void
    let remove: (String) -> Void
    /// How many batches are still being copied.
    @Binding var adding: Int

    @State private var choosingFromLibrary = false
    @State private var fromLibrary: [PhotosPickerItem] = []
    @State private var choosingFiles = false
    @State private var isDropTarget = false
    @State private var message: String?
    @State private var previewing: URL?

    private static let columns = Array(repeating: GridItem(.fixed(84), spacing: 8), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !names.isEmpty {
                LazyVGrid(columns: Self.columns, alignment: .leading, spacing: 8) {
                    ForEach(names, id: \.self) { name in
                        PhotoTile(url: photos.url(for: name), open: { previewing = photos.url(for: name) }, remove: { remove(name) })
                    }
                }
            }
            HStack(spacing: 8) {
                Button(sized: "From Photos…") { choosingFromLibrary = true }
                    .photosPicker(isPresented: $choosingFromLibrary, selection: $fromLibrary, matching: .images, preferredItemEncoding: .current)
                Button(sized: "From Files…") { choosingFiles = true }
                    .fileImporter(isPresented: $choosingFiles, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
                        switch result {
                        case .success(let urls): add(urls.map { url in { ImportedPhoto(file: url, isTemporary: false) } })
                        case .failure(let error): message = error.localizedDescription
                        }
                    }
                if adding > 0 { ProgressView().controlSize(.small) }
            }
            Text(message ?? (names.isEmpty ? "You can also drag pictures here." : "Click a picture to see it full size."))
                .text(.note)
                .foregroundStyle(message == nil ? Color.note : .primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .background {
            if isDropTarget { RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(0.18)).padding(-8) }
        }
        .dropDestination(for: ImportedPhoto.self) { dropped, _ in
            // A drop arrives in whatever order its files finished loading.
            let inOrder = dropped.sorted { $0.file.lastPathComponent.localizedStandardCompare($1.file.lastPathComponent) == .orderedAscending }
            add(inOrder.map { photo in { photo } })
            return !dropped.isEmpty
        } isTargeted: { isDropTarget = $0 }
        .onChange(of: fromLibrary) { _, items in
            guard !items.isEmpty else { return }
            fromLibrary = []
            add(items.map { item in { try await item.loadTransferable(type: ImportedPhoto.self) } })
        }
        .quickLookPreview($previewing, in: names.map(photos.url))
    }

    /// Brings pictures in one at a time, in order. One that fails doesn't stop the rest.
    private func add(_ incoming: [() async throws -> ImportedPhoto?]) {
        message = nil
        adding += 1
        Task {
            var problems: [String] = []
            for load in incoming {
                do {
                    guard let photo = try await load() else { throw CocoaError(.fileReadUnknown) }
                    attach(try await photo.keep(in: photos))
                } catch let error as PhotoFiles.NotAPicture {
                    problems.append(error.localizedDescription)
                } catch {
                    problems.append("A picture couldn't be added. \(error.localizedDescription)")
                }
            }
            adding -= 1
            if let first = problems.first { message = problems.count == 1 ? first : "\(problems.count) pictures couldn't be added. \(first)" }
        }
    }
}

/// A picture on its way in, from Finder, the Photos library or a drag.
struct ImportedPhoto: Transferable, Sendable {
    let file: URL
    let isTemporary: Bool

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            // The file handed over is only good until this returns.
            let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let copy = folder.appending(path: received.file.lastPathComponent)
            try FileManager.default.copyItem(at: received.file.resolvingSymlinksInPath(), to: copy)
            return ImportedPhoto(file: copy, isTemporary: true)
        }
    }

    /// Off the main thread, because a memory card or network drive can be slow.
    @concurrent func keep(in photos: PhotoFiles) async throws -> String {
        defer { if isTemporary { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) } }
        return try photos.add(file)
    }
}

private struct PhotoTile: View {
    let url: URL
    let open: () -> Void
    let remove: () -> Void

    var body: some View {
        Button(action: open) { PhotoThumbnail(url: url, size: 84) }
            .buttonStyle(.plain)
            .accessibilityLabel(url.deletingPathExtension().lastPathComponent)
            .overlay(alignment: .topTrailing) {
                Button("Remove photo", systemImage: "xmark.circle.fill", action: remove)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .font(.system(size: 16))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .black.opacity(0.65))
                    .padding(4)
                    .help("Remove this photo")
            }
            .contextMenu {
                Button("Open", action: open)
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                Divider()
                Button("Remove Photo", role: .destructive, action: remove)
            }
    }
}

/// A small square crop of a picture.
struct PhotoThumbnail: View {
    let url: URL
    let size: CGFloat

    @State private var image: CGImage?
    @State private var isMissing = false

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.09)
            .fill(.quaternary)
            .frame(width: size, height: size)
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1).resizable().scaledToFill().frame(width: size, height: size)
                } else if isMissing {
                    Image(systemName: "photo.badge.exclamationmark").foregroundStyle(.secondary).help("This picture's file is missing.")
                }
            }
            .clipShape(.rect(cornerRadius: size * 0.09))
            .contentShape(.rect)
            .task(id: url) {
                image = await Self.load(url, pixels: size * 4)
                isMissing = image == nil
            }
    }

    @concurrent private static func load(_ url: URL, pixels: CGFloat) async -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            // Turns pictures the way the camera was held.
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
        ] as CFDictionary)
    }
}
