import AppKit
import OSLog
import SwiftUI

private let log = Logger(subsystem: "app.redstring.RedString", category: "library")

/// A board the app has opened or saved before.
struct LibraryEntry: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    /// App-scoped security bookmark, so the sandboxed app can reopen the file after relaunch.
    var bookmark: Data?
    var path: String
    var lastOpened: Date

    var url: URL { URL(fileURLWithPath: path) }
    var displayName: String { url.deletingPathExtension().lastPathComponent }
}

/// What the home window shows about a board without opening it.
struct BoardSummary: Sendable {
    var caseTitle: String
    var theme: BoardTheme
    var itemCount: Int
    var photoCount: Int
    var threadCount: Int
    var modified: Date?
}

/// The boards Red String knows about, newest first, plus cached summaries and thumbnails.
/// Entries persist in user defaults with security-scoped bookmarks.
@MainActor
@Observable
final class BoardLibrary {
    static let shared = BoardLibrary()

    private static let defaultsKey = "RedString.library"
    private static let thumbnailWidth: CGFloat = 640

    private(set) var entries: [LibraryEntry] = []
    private(set) var summaries: [String: BoardSummary] = [:]
    private(set) var thumbnails: [String: NSImage] = [:]
    private(set) var missing: Set<String> = []
    @ObservationIgnored private var isRefreshing = false

    /// URLs we currently hold security-scoped access to (kept for boards being opened, so they can be saved).
    @ObservationIgnored private var accessed: Set<URL> = []

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.defaultsKey),
           let decoded = try? JSONDecoder().decode([LibraryEntry].self, from: data) {
            entries = decoded
        }
    }

    // MARK: Lists

    /// Most recently opened boards that still exist.
    var recent: [LibraryEntry] {
        Array(entries.filter { !missing.contains($0.path) }.sorted { $0.lastOpened > $1.lastOpened }.prefix(12))
    }

    func sorted(by order: LibrarySortOrder) -> [LibraryEntry] {
        switch order {
        case .lastOpened:
            entries.sorted { $0.lastOpened > $1.lastOpened }
        case .lastModified:
            entries.sorted {
                (summaries[$0.path]?.modified ?? .distantPast) > (summaries[$1.path]?.modified ?? .distantPast)
            }
        case .name:
            entries.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
        }
    }

    // MARK: Recording

    /// Called whenever a board window shows a document that lives on disk.
    func record(_ url: URL, opened: Date = .now) {
        let url = url.standardizedFileURL
        let bookmark = try? url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
        if let index = entries.firstIndex(where: { $0.path == url.path }) {
            entries[index].lastOpened = opened
            if let bookmark { entries[index].bookmark = bookmark }
        } else {
            entries.append(LibraryEntry(id: UUID(), bookmark: bookmark, path: url.path, lastOpened: opened))
        }
        markFound(url.path)
        save()
    }

    func remove(_ entry: LibraryEntry) {
        entries.removeAll { $0.id == entry.id }
        summaries[entry.path] = nil
        thumbnails[entry.path] = nil
        markFound(entry.path)
        save()
    }

    func removeMissing() {
        guard !missing.isEmpty else { return }
        entries.removeAll { missing.contains($0.path) }
        missing.removeAll()
        save()
    }

    private func markFound(_ path: String) {
        if missing.contains(path) { missing.remove(path) }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        }
    }

    // MARK: Access

    /// Resolves the entry's bookmark (following moves and renames) and starts security-scoped
    /// access. Returns nil when the board no longer exists.
    func accessibleURL(for entry: LibraryEntry, keepAccess: Bool) -> URL? {
        var url = entry.url
        if let bookmark = entry.bookmark {
            var stale = false
            if let resolved = try? URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &stale) {
                url = resolved
                if stale || resolved.path != entry.path, let index = entries.firstIndex(where: { $0.id == entry.id }) {
                    let started = resolved.startAccessingSecurityScopedResource()
                    entries[index].path = resolved.path
                    entries[index].bookmark = (try? resolved.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)) ?? bookmark
                    if started { resolved.stopAccessingSecurityScopedResource() }
                    save()
                }
            }
        }
        let started = url.startAccessingSecurityScopedResource()
        guard FileManager.default.fileExists(atPath: url.path) else {
            if started { url.stopAccessingSecurityScopedResource() }
            if !missing.contains(entry.path) { missing.insert(entry.path) }
            return nil
        }
        if keepAccess {
            if started { accessed.insert(url) }
        } else if started {
            url.stopAccessingSecurityScopedResource()
        }
        return url
    }

    // MARK: Refresh

    /// Picks up the system's Open Recent list, checks every board still exists, and reloads the
    /// summary and thumbnail of any board that changed on disk since it was last read.
    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        let known = Set(entries.map(\.path))
        for url in NSDocumentController.shared.recentDocumentURLs
        where !known.contains(url.standardizedFileURL.path) && FileManager.default.fileExists(atPath: url.path) {
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            record(url, opened: modified ?? .distantPast)
        }

        for entry in entries {
            guard let url = accessibleURL(for: entry, keepAccess: false) else { continue }
            let path = entries.first(where: { $0.id == entry.id })?.path ?? entry.path
            markFound(path)
            let started = url.startAccessingSecurityScopedResource()
            let modified = (try? url.appendingPathComponent(BoardDocument.boardFileName).resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if let cached = summaries[path], cached.modified == modified, thumbnails[path] != nil {
                if started { url.stopAccessingSecurityScopedResource() }
                continue
            }
            let loaded = await Task.detached(priority: .utility) { Self.read(url) }.value
            if started { url.stopAccessingSecurityScopedResource() }
            guard let loaded else {
                log.error("Couldn't read board at \(url.path, privacy: .private)")
                continue
            }

            let board = loaded.board
            summaries[path] = BoardSummary(
                caseTitle: board.title,
                theme: board.theme,
                itemCount: board.items.count,
                photoCount: board.items.filter { $0.photo != nil }.count,
                threadCount: board.connections.count,
                modified: modified
            )
            thumbnails[path] = Self.renderThumbnail(board: board, imageData: loaded.images)
            log.info("Loaded preview of \(url.lastPathComponent, privacy: .private): \(board.items.count) items, thumbnail \(self.thumbnails[path] == nil ? "failed" : "ok", privacy: .public)")
            // Let the UI breathe between boards.
            await Task.yield()
        }
    }

    /// Reads `board.json` and the referenced images from a `.redstring` package.
    nonisolated private static func read(_ url: URL) -> (board: Board, images: [String: Data])? {
        let jsonURL = url.appendingPathComponent(BoardDocument.boardFileName)
        guard let json = try? Data(contentsOf: jsonURL),
              let board = try? JSONDecoder().decode(Board.self, from: json)
        else { return nil }
        var images: [String: Data] = [:]
        let folder = url.appendingPathComponent(BoardDocument.imagesFolderName)
        for id in board.referencedImageIDs {
            if let data = try? Data(contentsOf: folder.appendingPathComponent(id)) {
                images[id] = data
            }
        }
        return (board, images)
    }

    /// A 16:10 snapshot of the evidence, drawn with the same view the exporter uses.
    static func renderThumbnail(board: Board, imageData: [String: Data]) -> NSImage? {
        let aspect: CGFloat = 16 / 10
        var rect = board.contentBounds?.insetBy(dx: -70, dy: -70) ?? CGRect(x: -480, y: -300, width: 960, height: 600)
        if rect.width / rect.height < aspect {
            let w = rect.height * aspect
            rect = rect.insetBy(dx: (rect.width - w) / 2, dy: 0)
        } else {
            let h = rect.width / aspect
            rect = rect.insetBy(dx: 0, dy: (rect.height - h) / 2)
        }

        var images: [UUID: NSImage] = [:]
        for item in board.items {
            if let id = item.photo?.imageID, let data = imageData[id], let image = downsample(data, maxPixels: 420) {
                images[item.id] = image
            }
        }

        let renderer = ImageRenderer(content: ExportBoardView(board: board, rect: rect, images: images))
        renderer.proposedSize = ProposedViewSize(rect.size)
        renderer.scale = thumbnailWidth / rect.width
        guard let cg = renderer.cgImage else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: thumbnailWidth / 2, height: thumbnailWidth / 2 / aspect))
    }

    private static func downsample(_ data: Data, maxPixels: Int) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
}

extension BoardLibrary {
    enum OpenError: LocalizedError {
        case missing(String)

        var errorDescription: String? {
            switch self {
            case .missing(let name): "“\(name)” has been moved or deleted."
            }
        }
    }

    /// Opens a library board in its own window (or brings it forward if it's already open).
    func open(_ entry: LibraryEntry, using openDocument: OpenDocumentAction) async throws {
        guard let url = accessibleURL(for: entry, keepAccess: true) else {
            throw OpenError.missing(entry.displayName)
        }
        try await openDocument(at: url)
        record(url)
    }
}

enum LibrarySortOrder: String, CaseIterable, Identifiable {
    case lastOpened
    case lastModified
    case name

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .lastOpened: "Last Opened"
        case .lastModified: "Last Modified"
        case .name: "Name"
        }
    }
}

/// Opens the home window from places that have no SwiftUI environment (the app delegate, or a
/// board window closing). Any view that can see `openWindow` registers it here.
@MainActor
enum HomeWindow {
    static let id = "home"

    private static var openAction: OpenWindowAction?
    private static var liveBoardWindows = 0
    private static var terminating = false

    static func register(_ action: OpenWindowAction) {
        openAction = action
    }

    static func show() {
        openAction?(id: id)
    }

    static func boardWindowAppeared() {
        liveBoardWindows += 1
    }

    /// When the last board closes, bring the home window back so there's always a way in.
    static func boardWindowDisappeared() {
        liveBoardWindows = max(liveBoardWindows - 1, 0)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            if liveBoardWindows == 0, !terminating, NSDocumentController.shared.documents.isEmpty {
                show()
            }
        }
    }

    static func appWillTerminate() {
        terminating = true
    }
}
