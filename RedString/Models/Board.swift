import Foundation
import CoreGraphics

// MARK: - Enumerations

enum BoardTheme: String, Codable, CaseIterable, Identifiable, Sendable {
    case classicCork
    case midnightNoir

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .classicCork: "Classic Cork"
        case .midnightNoir: "Midnight Noir"
        }
    }

    var shortName: String {
        switch self {
        case .classicCork: "Cork"
        case .midnightNoir: "Noir"
        }
    }
}

enum PaperStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case typewriter
    case legalPad
    case indexCard
    case sticky

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .typewriter: "Typewriter Sheet"
        case .legalPad: "Yellow Legal Pad"
        case .indexCard: "3×5 Index Card"
        case .sticky: "Sticky Note"
        }
    }

    var symbolName: String {
        switch self {
        case .typewriter: "doc.text"
        case .legalPad: "list.bullet.rectangle.portrait"
        case .indexCard: "rectangle.and.pencil.and.ellipsis"
        case .sticky: "note.text"
        }
    }
}

enum StickyColor: String, Codable, CaseIterable, Identifiable, Sendable {
    case yellow
    case mint
    case pink

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .yellow: "Yellow"
        case .mint: "Mint Green"
        case .pink: "Pale Pink"
        }
    }
}

enum PhotoFrame: String, Codable, CaseIterable, Identifiable, Sendable {
    case polaroid
    case glossy

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .polaroid: "Polaroid"
        case .glossy: "Glossy Print"
        }
    }
}

enum PhotoMount: String, Codable, CaseIterable, Identifiable, Sendable {
    case tape
    case pushpin

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .tape: "Masking Tape"
        case .pushpin: "Pushpin"
        }
    }
}

enum InkColor: String, Codable, CaseIterable, Identifiable, Sendable {
    case red
    case blue

    var id: String { rawValue }
    var displayName: String { self == .red ? "Red Ink" : "Blue Ink" }
}

enum YarnColor: String, Codable, CaseIterable, Identifiable, Sendable {
    case crimson
    case cobalt
    case amber
    case chalk
    case forest
    case violet
    case rose
    case tangerine
    case teal
    case jute
    case jet

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .crimson: "Crimson Red"
        case .cobalt: "Cobalt Blue"
        case .amber: "Amber Yellow"
        case .chalk: "Chalk White"
        case .forest: "Forest Green"
        case .violet: "Violet"
        case .rose: "Rose Pink"
        case .tangerine: "Tangerine"
        case .teal: "Teal"
        case .jute: "Natural Jute"
        case .jet: "Jet Black"
        }
    }

    var meaning: String {
        switch self {
        case .crimson: "Primary lead"
        case .cobalt: "Timeline"
        case .amber: "Financial"
        case .chalk: "Unverified theory"
        case .forest: "Witness account"
        case .violet: "Motive"
        case .rose: "Relationship"
        case .tangerine: "Movement or location"
        case .teal: "Communication"
        case .jute: "Physical evidence"
        case .jet: "Cold lead"
        }
    }

    /// Light yarns need dark text and checkmarks on top of them.
    var isLight: Bool {
        switch self {
        case .amber, .chalk, .jute, .tangerine, .rose: true
        default: false
        }
    }
}

enum PinColor: String, Codable, CaseIterable, Identifiable, Sendable {
    case red
    case blue
    case yellow
    case green
    case purple
    case orange
    case black
    case white

    var id: String { rawValue }
    var displayName: String { rawValue.capitalized }
}

// MARK: - Content

struct Stamp: Codable, Equatable, Hashable, Sendable {
    var text: String
    var ink: InkColor
    /// Degrees. Stamps are slapped on at a jaunty angle.
    var angle: Double

    static let presets = ["SUSPECT", "VERIFIED", "ALIBI", "CONFIDENTIAL", "DEAD END"]
}

/// Typeface for notes, captions and tags. A board has a default; any note or photo can override it.
enum BoardFont: String, Codable, CaseIterable, Identifiable, Sendable {
    case helvetica
    case serif
    case typewriter
    case courier
    case rounded
    case handwriting
    case marker
    /// Each paper style's own look: Courier typewriter sheets, handwritten pads and cards.
    case paperOriginals

    static let `default`: BoardFont = .helvetica

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .helvetica: "Helvetica"
        case .serif: "Serif (New York)"
        case .typewriter: "American Typewriter"
        case .courier: "Courier"
        case .rounded: "Rounded"
        case .handwriting: "Handwriting"
        case .marker: "Marker"
        case .paperOriginals: "Original Paper Fonts"
        }
    }
}

struct PaperContent: Codable, Equatable, Sendable {
    var style: PaperStyle
    var stickyColor: StickyColor
    var title: String
    var body: String
    /// nil follows the board's default font.
    var font: BoardFont? = nil
}

struct PhotoContent: Codable, Equatable, Sendable {
    /// File name inside the package's `Images/` folder. `nil` renders a silhouette placeholder.
    var imageID: String?
    var frame: PhotoFrame
    var mount: PhotoMount
    var caption: String
    /// Width / height of the source image, used to size glossy prints.
    var aspect: Double
    /// Caption font; nil follows the board's default font.
    var font: BoardFont? = nil
}

enum ItemContent: Codable, Equatable, Sendable {
    case paper(PaperContent)
    case photo(PhotoContent)
}

// MARK: - Items & Connections

struct BoardItem: Codable, Identifiable, Equatable, Sendable {
    var id: UUID
    var content: ItemContent
    /// Center of the item in board coordinates.
    var center: CGPoint
    /// Degrees, clockwise.
    var rotation: Double
    var z: Double
    var pinColor: PinColor
    var stamp: Stamp?

    init(id: UUID = UUID(), content: ItemContent, center: CGPoint, rotation: Double = 0, z: Double = 0, pinColor: PinColor = .red, stamp: Stamp? = nil) {
        self.id = id
        self.content = content
        self.center = center
        self.rotation = rotation
        self.z = z
        self.pinColor = pinColor
        self.stamp = stamp
    }

    static func randomTilt() -> Double {
        Double.random(in: -3...3)
    }

    var isPaper: Bool {
        if case .paper = content { return true }
        return false
    }

    var isPhoto: Bool {
        if case .photo = content { return true }
        return false
    }

    var paper: PaperContent? {
        if case .paper(let p) = content { return p }
        return nil
    }

    var photo: PhotoContent? {
        if case .photo(let p) = content { return p }
        return nil
    }

    // Key-path friendly accessors used by Inspector bindings. Setters are no-ops for the wrong kind.

    var paperStyle: PaperStyle {
        get { paper?.style ?? .typewriter }
        set { modifyPaper { $0.style = newValue } }
    }

    var stickyColor: StickyColor {
        get { paper?.stickyColor ?? .yellow }
        set { modifyPaper { $0.stickyColor = newValue } }
    }

    var title: String {
        get { paper?.title ?? "" }
        set { modifyPaper { $0.title = newValue } }
    }

    var body: String {
        get { paper?.body ?? "" }
        set { modifyPaper { $0.body = newValue } }
    }

    var caption: String {
        get { photo?.caption ?? "" }
        set { modifyPhoto { $0.caption = newValue } }
    }

    var photoFrame: PhotoFrame {
        get { photo?.frame ?? .polaroid }
        set { modifyPhoto { $0.frame = newValue } }
    }

    /// The item's own font override (nil means the board default).
    var font: BoardFont? {
        get { paper?.font ?? photo?.font }
        set {
            modifyPaper { $0.font = newValue }
            modifyPhoto { $0.font = newValue }
        }
    }

    var photoMount: PhotoMount {
        get { photo?.mount ?? .tape }
        set { modifyPhoto { $0.mount = newValue } }
    }

    mutating func modifyPaper(_ change: (inout PaperContent) -> Void) {
        guard case .paper(var p) = content else { return }
        change(&p)
        content = .paper(p)
    }

    mutating func modifyPhoto(_ change: (inout PhotoContent) -> Void) {
        guard case .photo(var p) = content else { return }
        change(&p)
        content = .photo(p)
    }

    /// Text used by Evidence Spotlight.
    var searchableText: String {
        var parts: [String] = []
        switch content {
        case .paper(let p):
            parts += [p.title, p.body, p.style.displayName]
        case .photo(let p):
            parts += [p.caption, "photo", p.frame.displayName]
        }
        if let stamp { parts.append(stamp.text) }
        return parts.joined(separator: " ")
    }

    var kindName: String {
        switch content {
        case .paper(let p): p.style.displayName
        case .photo(let p): p.frame == .polaroid ? "Polaroid Photo" : "Glossy Evidence Print"
        }
    }
}

struct Connection: Codable, Identifiable, Equatable, Sendable {
    var id: UUID
    var from: UUID
    var to: UUID
    var color: YarnColor
    var tag: String?

    init(id: UUID = UUID(), from: UUID, to: UUID, color: YarnColor = .crimson, tag: String? = nil) {
        self.id = id
        self.from = from
        self.to = to
        self.color = color
        self.tag = tag
    }

    func touches(_ itemID: UUID) -> Bool { from == itemID || to == itemID }

    /// Non-optional view of `tag` for text fields; empty clears the tag.
    var tagText: String {
        get { tag ?? "" }
        set { tag = newValue.isEmpty ? nil : newValue }
    }

    var trimmedTag: String? {
        guard let tag else { return nil }
        let t = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}

// MARK: - Board

struct Board: Codable, Equatable, Sendable {
    var formatVersion: Int = 1
    var title: String
    var theme: BoardTheme
    var items: [BoardItem]
    var connections: [Connection]
    /// Default font for notes, captions and tags; nil (older files) means `BoardFont.default`.
    var font: BoardFont? = nil

    var defaultFont: BoardFont { font ?? .default }

    static var empty: Board {
        Board(title: "Untitled Case", theme: .classicCork, items: [], connections: [])
    }

    func item(_ id: UUID) -> BoardItem? {
        items.first { $0.id == id }
    }

    func index(of id: UUID) -> Int? {
        items.firstIndex { $0.id == id }
    }

    func connection(_ id: UUID) -> Connection? {
        connections.first { $0.id == id }
    }

    var maxZ: Double { items.map(\.z).max() ?? 0 }
    var minZ: Double { items.map(\.z).min() ?? 0 }

    mutating func updateItem(_ id: UUID, _ change: (inout BoardItem) -> Void) {
        guard let i = index(of: id) else { return }
        change(&items[i])
    }

    mutating func updateConnection(_ id: UUID, _ change: (inout Connection) -> Void) {
        guard let i = connections.firstIndex(where: { $0.id == id }) else { return }
        change(&connections[i])
    }

    mutating func removeItems(_ ids: Set<UUID>) {
        items.removeAll { ids.contains($0.id) }
        connections.removeAll { ids.contains($0.from) || ids.contains($0.to) }
    }

    func hasConnection(between a: UUID, and b: UUID) -> Bool {
        connections.contains { ($0.from == a && $0.to == b) || ($0.from == b && $0.to == a) }
    }

    var referencedImageIDs: Set<String> {
        Set(items.compactMap { $0.photo?.imageID })
    }

    /// Items sorted back-to-front.
    var itemsByDepth: [BoardItem] {
        items.sorted { $0.z < $1.z }
    }
}
