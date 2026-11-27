import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    /// `.redstring` package: `board.json` + `Images/<id>.<ext>`.
    static let redStringBoard = UTType(exportedAs: "app.redstring.board", conformingTo: .package)
}

/// Immutable copy of the document handed to the background writer.
struct BoardSnapshot: Sendable {
    let board: Board
    let images: [String: Data]
}

/// The case file. Board state is published for SwiftUI; image bytes live alongside it and are
/// pruned to the referenced set on save. All mutation happens on the main actor through
/// `BoardController`, which registers undo (that is what marks the document as edited).
final class BoardDocument: ReferenceFileDocument, @unchecked Sendable {
    typealias Snapshot = BoardSnapshot

    static var readableContentTypes: [UTType] { [.redStringBoard] }
    static var writableContentTypes: [UTType] { [.redStringBoard] }

    static let boardFileName = "board.json"
    static let imagesFolderName = "Images"

    @Published var board: Board
    private(set) var images: [String: Data]

    init() {
        board = .empty
        images = [:]
    }

    /// A new, unsaved board that starts with the given contents (used for the sample case).
    init(board: Board) {
        self.board = board
        images = [:]
    }

    init(configuration: ReadConfiguration) throws {
        let root = configuration.file
        guard root.isDirectory,
              let children = root.fileWrappers,
              let json = children[Self.boardFileName]?.regularFileContents
        else {
            throw CocoaError(.fileReadCorruptFile)
        }
        board = try JSONDecoder().decode(Board.self, from: json)

        var loaded: [String: Data] = [:]
        if let folder = children[Self.imagesFolderName], let files = folder.fileWrappers {
            for (name, wrapper) in files {
                if let data = wrapper.regularFileContents {
                    loaded[name] = data
                }
            }
        }
        images = loaded
    }

    func snapshot(contentType: UTType) throws -> BoardSnapshot {
        let referenced = board.referencedImageIDs
        return BoardSnapshot(board: board, images: images.filter { referenced.contains($0.key) })
    }

    func fileWrapper(snapshot: BoardSnapshot, configuration: WriteConfiguration) throws -> FileWrapper {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let json = try encoder.encode(snapshot.board)

        var imageWrappers: [String: FileWrapper] = [:]
        for (name, data) in snapshot.images {
            let wrapper = FileWrapper(regularFileWithContents: data)
            wrapper.preferredFilename = name
            imageWrappers[name] = wrapper
        }

        let boardWrapper = FileWrapper(regularFileWithContents: json)
        boardWrapper.preferredFilename = Self.boardFileName
        let imagesWrapper = FileWrapper(directoryWithFileWrappers: imageWrappers)
        imagesWrapper.preferredFilename = Self.imagesFolderName

        return FileWrapper(directoryWithFileWrappers: [
            Self.boardFileName: boardWrapper,
            Self.imagesFolderName: imagesWrapper,
        ])
    }

    // MARK: Images

    func imageData(_ id: String) -> Data? {
        images[id]
    }

    /// Image bytes are append-only during a session so undo can always restore a photo.
    func storeImage(_ data: Data, id: String) {
        images[id] = data
    }
}
