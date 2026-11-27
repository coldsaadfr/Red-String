import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Transient interaction state

struct PendingString: Equatable {
    var fromID: UUID
    /// Free end of the thread in board coordinates.
    var point: CGPoint
    var targetID: UUID?
}

struct EditSession: Equatable {
    enum Field: Hashable { case title, body, caption }
    var itemID: UUID
    var title: String
    var body: String
    var caption: String
    var focus: Field
}

struct SnipAnimation: Identifiable {
    let id = UUID()
    /// Board-space curve at the moment of the cut.
    let curve: YarnCurve
    let cutT: CGFloat
    let color: YarnColor
    let start: Date

    static let duration: TimeInterval = 0.5
}

struct StringPopoverState: Equatable {
    var connectionID: UUID
    /// Screen-space anchor (canvas coordinates).
    var anchor: CGPoint
}

struct RotationOverride: Equatable {
    var id: UUID
    var angle: Double
}

enum ExportFormat {
    case png, pdf
}

enum ExportScope {
    case wholeBoard, viewport
}

private enum GestureSession {
    case moving(ids: Set<UUID>, started: Bool)
    case panning(start: CGPoint)
    case connecting
    case consumed
}

// MARK: - Controller

/// One per document window. Owns the camera, selection and every transient gesture state,
/// and funnels all model mutations through `mutate`, which records undo.
@MainActor
@Observable
final class BoardController {
    @ObservationIgnored let document: BoardDocument
    @ObservationIgnored weak var undoManager: UndoManager?
    @ObservationIgnored weak var hostView: NSView?

    // Camera
    var zoom: CGFloat = 1
    var pan: CGPoint = .zero
    var viewportSize: CGSize = .zero

    // Selection & interaction
    var selection: Set<UUID> = []
    var selectedConnectionID: UUID?
    var draggingIDs: Set<UUID> = []
    var dragOffset: CGSize = .zero
    var rotationOverride: RotationOverride?
    var hoveredItemID: UUID?
    var hoveredPinID: UUID?
    var pendingString: PendingString?
    var connectMode = false
    var activeYarnColor: YarnColor = .crimson
    var editing: EditSession?
    var snips: [SnipAnimation] = []
    var stringPopover: StringPopoverState?

    // Chrome
    var lightboxImageID: String?
    var spotlightActive = false
    var spotlightQuery = ""
    var spotlightFocusToken = 0
    var showMiniMap = true
    var showInspector = true
    var undoRevision = 0
    /// Whether the board is saved, has unsaved changes, has never been saved, or is locked.
    var saveState: SaveState = .neverSaved
    /// Where the board is saved, once it has been.
    var documentURL: URL?

    var spaceHeld = false {
        didSet {
            guard spaceHeld != oldValue else { return }
            if spaceHeld { NSCursor.openHand.push() } else { NSCursor.pop() }
        }
    }

    @ObservationIgnored private var gestureSession: GestureSession?
    @ObservationIgnored private var gestureStart: CGPoint?
    @ObservationIgnored private var cameraTask: Task<Void, Never>?
    @ObservationIgnored private var lastCoalesceKey: String?
    @ObservationIgnored private var lastCoalesceDate = Date.distantPast
    /// When the window first appeared, and the camera the automatic fit chose. While the window is
    /// still settling into its size, the fit is redone, unless the user has moved the camera since.
    @ObservationIgnored private var firstLayout: Date?
    @ObservationIgnored private var autoFitCamera: Camera?

    init(document: BoardDocument) {
        self.document = document
    }

    var board: Board { document.board }
    var camera: Camera { Camera(zoom: zoom, pan: pan) }
    var window: NSWindow? { hostView?.window }

    func toScreen(_ p: CGPoint) -> CGPoint { camera.toScreen(p) }
    func toBoard(_ p: CGPoint) -> CGPoint { camera.toBoard(p) }

    // MARK: - Mutation & undo

    /// Applies a change to the board and registers a single undo step.
    /// Calls sharing a `coalesceKey` within a short window collapse into one step (typing, sliders).
    func mutate(_ actionName: String, coalesceKey: String? = nil, animation: Animation? = nil, _ change: (inout Board) -> Void) {
        var next = document.board
        change(&next)
        guard next != document.board else { return }

        let now = Date()
        let coalesced = coalesceKey != nil && coalesceKey == lastCoalesceKey && now.timeIntervalSince(lastCoalesceDate) < 1.2
        lastCoalesceKey = coalesceKey
        lastCoalesceDate = now
        if !coalesced {
            registerUndo(restoring: document.board, actionName: actionName)
        }
        if let animation {
            withAnimation(animation) { document.board = next }
        } else {
            document.board = next
        }
        ensureDocumentKnowsItChanged()
    }

    private func registerUndo(restoring previous: Board, actionName: String) {
        guard let undoManager else { return }
        undoManager.registerUndo(withTarget: self) { controller in
            controller.lastCoalesceKey = nil
            controller.registerUndo(restoring: controller.document.board, actionName: actionName)
            controller.document.board = previous
            controller.pruneTransientState()
            controller.ensureDocumentKnowsItChanged()
        }
        undoManager.setActionName(actionName)
    }

    private func pruneTransientState() {
        let ids = Set(document.board.items.map(\.id))
        selection.formIntersection(ids)
        draggingIDs.formIntersection(ids)
        if let c = selectedConnectionID, document.board.connection(c) == nil { selectedConnectionID = nil }
        if let p = stringPopover, document.board.connection(p.connectionID) == nil { stringPopover = nil }
        if let e = editing, !ids.contains(e.itemID) { editing = nil }
    }

    var canUndo: Bool {
        _ = undoRevision
        return undoManager?.canUndo ?? false
    }

    var canRedo: Bool {
        _ = undoRevision
        return undoManager?.canRedo ?? false
    }

    func undo() {
        endEditing()
        if undoManager?.canUndo == true { undoManager?.undo() }
    }

    func redo() {
        if undoManager?.canRedo == true { undoManager?.redo() }
    }

    func itemBinding<Value: Equatable>(_ id: UUID, _ keyPath: WritableKeyPath<BoardItem, Value>, fallback: Value, actionName: String) -> Binding<Value> {
        let key = "item-\(id.uuidString)-\(keyPath)"
        return Binding(
            get: { [weak self] in
                self?.document.board.item(id)?[keyPath: keyPath] ?? fallback
            },
            set: { [weak self] newValue in
                self?.mutate(actionName, coalesceKey: key) { board in
                    board.updateItem(id) { $0[keyPath: keyPath] = newValue }
                }
            }
        )
    }

    func connectionBinding<Value: Equatable>(_ id: UUID, _ keyPath: WritableKeyPath<Connection, Value>, fallback: Value, actionName: String) -> Binding<Value> {
        let key = "conn-\(id.uuidString)-\(keyPath)"
        return Binding(
            get: { [weak self] in
                self?.document.board.connection(id)?[keyPath: keyPath] ?? fallback
            },
            set: { [weak self] newValue in
                self?.mutate(actionName, coalesceKey: key) { board in
                    board.updateConnection(id) { $0[keyPath: keyPath] = newValue }
                }
            }
        )
    }

    // MARK: - Live geometry (accounts for in-flight drags)

    func liveCenter(_ item: BoardItem) -> CGPoint {
        guard draggingIDs.contains(item.id) else { return item.center }
        return CGPoint(x: item.center.x + dragOffset.width, y: item.center.y + dragOffset.height)
    }

    func liveRotation(_ item: BoardItem) -> Double {
        if let r = rotationOverride, r.id == item.id { return r.angle }
        if editing?.itemID == item.id { return 0 }
        return item.rotation
    }

    func livePin(_ item: BoardItem) -> CGPoint {
        item.pinPoint(center: liveCenter(item), rotation: liveRotation(item), scale: draggingIDs.contains(item.id) ? 1.03 : 1)
    }

    func liveCurve(for connection: Connection, in board: Board) -> YarnCurve? {
        guard let a = board.item(connection.from), let b = board.item(connection.to) else { return nil }
        return YarnCurve(hanging: livePin(a), to: livePin(b))
    }

    func image(for item: BoardItem) -> NSImage? {
        guard let id = item.photo?.imageID else { return nil }
        return ThumbnailCache.shared.image(id: id, data: document.imageData(id))
    }

    // MARK: - Camera

    func viewportDidChange(_ size: CGSize) {
        guard size.width > 1, size.height > 1 else { return }
        viewportSize = size
        // A window often reports a small, temporary size before it reaches its real one. Fitting only
        // once used the temporary size and left the board tiny and pushed into a corner, so refit
        // for the first couple of seconds as long as the user hasn't panned or zoomed.
        let now = Date()
        if firstLayout == nil { firstLayout = now }
        let settling = now.timeIntervalSince(firstLayout ?? now) < 2
        if autoFitCamera == nil || (settling && camera == autoFitCamera) {
            zoomToFit(animated: false)
            autoFitCamera = camera
        }
    }

    func zoom(by factor: CGFloat, around anchor: CGPoint) {
        cameraTask?.cancel()
        let b = toBoard(anchor)
        let z = Camera.clampZoom(zoom * factor)
        zoom = z
        pan = CGPoint(x: anchor.x - b.x * z, y: anchor.y - b.y * z)
    }

    func panBy(dx: CGFloat, dy: CGFloat) {
        cameraTask?.cancel()
        pan = CGPoint(x: pan.x + dx, y: pan.y + dy)
    }

    private var viewportCenter: CGPoint {
        CGPoint(x: viewportSize.width / 2, y: viewportSize.height / 2)
    }

    func setZoom(_ target: CGFloat, animated: Bool = true) {
        let anchor = viewportCenter
        let b = toBoard(anchor)
        let z = Camera.clampZoom(target)
        setCamera(Camera(zoom: z, pan: CGPoint(x: anchor.x - b.x * z, y: anchor.y - b.y * z)), animated: animated)
    }

    func zoomIn() { setZoom(zoom * 1.25) }
    func zoomOut() { setZoom(zoom / 1.25) }
    func actualSize() { setZoom(1) }

    func zoomToFit(animated: Bool = true) {
        guard viewportSize.width > 1 else { return }
        let topInset: CGFloat = 64
        let available = CGSize(width: viewportSize.width, height: max(viewportSize.height - topInset, 100))
        guard let bounds = document.board.contentBounds?.insetBy(dx: -70, dy: -70) else {
            setCamera(Camera(zoom: 1, pan: CGPoint(x: viewportSize.width / 2, y: topInset + available.height / 2)), animated: animated)
            return
        }
        let z = Camera.clampZoom(min(available.width / bounds.width, available.height / bounds.height, 1.3))
        let p = CGPoint(
            x: viewportSize.width / 2 - bounds.midX * z,
            y: topInset + available.height / 2 - bounds.midY * z
        )
        setCamera(Camera(zoom: z, pan: p), animated: animated)
    }

    func centerOn(_ boardPoint: CGPoint, animated: Bool = false) {
        let p = CGPoint(x: viewportSize.width / 2 - boardPoint.x * zoom, y: viewportSize.height / 2 - boardPoint.y * zoom)
        setCamera(Camera(zoom: zoom, pan: p), animated: animated)
    }

    /// Camera moves are animated manually so the Canvas-drawn layers stay in lock-step with the item views.
    func setCamera(_ target: Camera, animated: Bool) {
        cameraTask?.cancel()
        guard animated else {
            zoom = target.zoom
            pan = target.pan
            return
        }
        let from = camera
        cameraTask = Task { @MainActor [weak self] in
            let start = Date()
            let duration = 0.38
            while !Task.isCancelled {
                let t = min(1, Date().timeIntervalSince(start) / duration)
                let e = 1 - pow(1 - t, 3)
                guard let self else { return }
                self.zoom = from.zoom + (target.zoom - from.zoom) * e
                self.pan = CGPoint(x: from.pan.x + (target.pan.x - from.pan.x) * e, y: from.pan.y + (target.pan.y - from.pan.y) * e)
                if t >= 1 { break }
                try? await Task.sleep(for: .milliseconds(8))
            }
        }
    }

    /// Where new evidence lands: the middle of the view, nudged so repeated adds fan out.
    private func nextDropPoint() -> CGPoint {
        let c = toBoard(viewportSize.width > 1 ? viewportCenter : .zero)
        return CGPoint(x: c.x + .random(in: -60...60), y: c.y + .random(in: -40...40))
    }

    // MARK: - Background gestures

    func backgroundDragChanged(start: CGPoint, translation: CGSize) {
        if gestureSession == nil || gestureStart != start {
            gestureStart = start
            cameraTask?.cancel()
            endEditing()
            stringPopover = nil
            let clicks = NSApp.currentEvent?.clickCount ?? 1
            if clicks >= 2 {
                gestureSession = .consumed
                addPaper(.sticky, at: toBoard(start))
                return
            }
            if !NSEvent.modifierFlags.contains(.shift) { selection = [] }
            selectedConnectionID = nil
            gestureSession = .panning(start: pan)
        }
        if case .panning(let origin) = gestureSession {
            pan = CGPoint(x: origin.x + translation.width, y: origin.y + translation.height)
        }
    }

    func backgroundDragEnded() {
        gestureSession = nil
        gestureStart = nil
    }

    // MARK: - Item gestures

    func itemDragChanged(_ item: BoardItem, start: CGPoint, location: CGPoint, translation: CGSize) {
        if gestureSession == nil || gestureStart != start {
            gestureStart = start
            beginItemGesture(item, start: start, location: location)
        }
        switch gestureSession {
        case .panning(let origin):
            pan = CGPoint(x: origin.x + translation.width, y: origin.y + translation.height)
        case .connecting:
            updatePending(screenPoint: location)
        case .moving(let ids, let started):
            if !started {
                guard hypot(translation.width, translation.height) > 3 else { return }
                gestureSession = .moving(ids: ids, started: true)
                draggingIDs = ids
            }
            dragOffset = CGSize(width: translation.width / zoom, height: translation.height / zoom)
        case .consumed, .none:
            break
        }
    }

    private func beginItemGesture(_ item: BoardItem, start: CGPoint, location: CGPoint) {
        cameraTask?.cancel()
        stringPopover = nil
        if spaceHeld {
            gestureSession = .panning(start: pan)
            return
        }
        let clicks = NSApp.currentEvent?.clickCount ?? 1
        if clicks >= 2 {
            gestureSession = .consumed
            handleDoubleClick(item, at: toBoard(start))
            return
        }
        if editing?.itemID != item.id { endEditing() }
        selectedConnectionID = nil

        if connectMode {
            selection = [item.id]
            pendingString = PendingString(fromID: item.id, point: toBoard(location), targetID: nil)
            gestureSession = .connecting
            return
        }

        let flags = NSEvent.modifierFlags
        if flags.contains(.shift) || flags.contains(.command) {
            if selection.contains(item.id) {
                selection.remove(item.id)
                gestureSession = .consumed
                return
            }
            selection.insert(item.id)
        } else if !selection.contains(item.id) {
            selection = [item.id]
        }
        gestureSession = .moving(ids: selection, started: false)
    }

    func itemDragEnded(_ item: BoardItem) {
        defer {
            gestureSession = nil
            gestureStart = nil
        }
        switch gestureSession {
        case .connecting:
            finishPending()
        case .moving(let ids, let started):
            if started {
                commitMove(ids)
            } else if selection.count > 1, !NSEvent.modifierFlags.contains(.shift), !NSEvent.modifierFlags.contains(.command) {
                selection = [item.id]
            }
        default:
            break
        }
    }

    private func commitMove(_ ids: Set<UUID>) {
        let offset = dragOffset
        let base = document.board.maxZ
        let ordered = document.board.itemsByDepth.filter { ids.contains($0.id) }
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) {
            mutate(ids.count == 1 ? "Move Evidence" : "Move \(ids.count) Items") { board in
                for (i, it) in ordered.enumerated() {
                    board.updateItem(it.id) {
                        $0.center.x += offset.width
                        $0.center.y += offset.height
                        $0.z = base + 1 + Double(i)
                    }
                }
            }
            draggingIDs = []
            dragOffset = .zero
        }
    }

    private func handleDoubleClick(_ item: BoardItem, at boardPoint: CGPoint) {
        selection = [item.id]
        switch item.content {
        case .paper:
            let local = item.localPoint(of: boardPoint)
            beginEditing(item, focus: local.y < item.size.height * 0.22 ? .title : .body)
        case .photo(let photo):
            let local = item.localPoint(of: boardPoint)
            if photo.frame == .polaroid, local.y > PolaroidMetrics.topBorder + PolaroidMetrics.photoSide {
                beginEditing(item, focus: .caption)
            } else if let id = photo.imageID {
                endEditing()
                lightboxImageID = id
            } else {
                replaceImage(for: item.id)
            }
        }
    }

    // MARK: - Rotation handle

    func rotationDragChanged(_ item: BoardItem, start: CGPoint, location: CGPoint) {
        let c = toScreen(item.center)
        let a0 = atan2(start.y - c.y, start.x - c.x)
        let a1 = atan2(location.y - c.y, location.x - c.x)
        var degrees = item.rotation + Double(a1 - a0) * 180 / .pi
        if NSEvent.modifierFlags.contains(.shift) { degrees = (degrees / 15).rounded() * 15 }
        while degrees > 180 { degrees -= 360 }
        while degrees < -180 { degrees += 360 }
        rotationOverride = RotationOverride(id: item.id, angle: degrees)
    }

    func rotationDragEnded() {
        guard let r = rotationOverride else { return }
        mutate("Rotate") { $0.updateItem(r.id) { $0.rotation = r.angle } }
        rotationOverride = nil
    }

    // MARK: - Pins & strings

    func pinDragChanged(_ item: BoardItem, location: CGPoint) {
        if pendingString == nil {
            endEditing()
            stringPopover = nil
            pendingString = PendingString(fromID: item.id, point: toBoard(location), targetID: nil)
        }
        updatePending(screenPoint: location)
    }

    func pinDragEnded() {
        finishPending()
    }

    private func updatePending(screenPoint: CGPoint) {
        guard var p = pendingString else { return }
        p.point = toBoard(screenPoint)
        p.targetID = connectionTarget(near: screenPoint, excluding: p.fromID)
        pendingString = p
    }

    private func connectionTarget(near screen: CGPoint, excluding source: UUID) -> UUID? {
        var best: (id: UUID, d: CGFloat)?
        for item in document.board.items where item.id != source {
            let d = toScreen(livePin(item)).distance(to: screen)
            if d < 30, d < (best?.d ?? .infinity) { best = (item.id, d) }
        }
        if let best { return best.id }
        let bp = toBoard(screen)
        return document.board.itemsByDepth.reversed().first { $0.id != source && $0.contains(bp) }?.id
    }

    private func finishPending() {
        if let p = pendingString, let target = p.targetID {
            connect(p.fromID, target)
        }
        pendingString = nil
    }

    func connect(_ a: UUID, _ b: UUID) {
        guard a != b, !document.board.hasConnection(between: a, and: b) else { return }
        let connection = Connection(from: a, to: b, color: activeYarnColor)
        mutate("Connect Evidence") { $0.connections.append(connection) }
    }

    func stringClicked(_ id: UUID, at screen: CGPoint) {
        if NSEvent.modifierFlags.contains(.option) {
            snip(id, atScreenPoint: screen)
            return
        }
        endEditing()
        selection = []
        selectedConnectionID = id
        let next = StringPopoverState(connectionID: id, anchor: screen)
        if stringPopover == nil {
            stringPopover = next
        } else {
            // Dismiss first so the popover re-anchors at the new click point.
            stringPopover = nil
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(120))
                self?.stringPopover = next
            }
        }
    }

    func selectConnection(_ id: UUID) {
        endEditing()
        selection = []
        selectedConnectionID = id
    }

    func snip(_ id: UUID, atScreenPoint screen: CGPoint?) {
        let board = document.board
        guard let connection = board.connection(id) else { return }
        if let curve = liveCurve(for: connection, in: board) {
            let t = screen.map { curve.nearestT(to: toBoard($0)) } ?? 0.5
            let snip = SnipAnimation(curve: curve, cutT: min(max(t, 0.1), 0.9), color: connection.color, start: Date())
            snips.append(snip)
            let snipID = snip.id
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(Int(SnipAnimation.duration * 1000) + 80))
                self?.snips.removeAll { $0.id == snipID }
            }
        }
        mutate("Snip Thread") { $0.connections.removeAll { $0.id == id } }
        if selectedConnectionID == id { selectedConnectionID = nil }
        stringPopover = nil
    }

    func setConnectionColor(_ id: UUID, _ color: YarnColor) {
        mutate("Change Thread Color") { $0.updateConnection(id) { $0.color = color } }
    }

    // MARK: - Adding evidence

    static func defaultText(for style: PaperStyle) -> (title: String, body: String) {
        switch style {
        case .typewriter: ("NEW STATEMENT", "Double-click to type the report…")
        case .legalPad: ("Notes", "Double-click to jot down notes…")
        case .indexCard: ("Person of Interest", "Double-click to add details…")
        case .sticky: ("Lead", "Double-click to edit")
        }
    }

    func addPaper(_ style: PaperStyle, at point: CGPoint? = nil, stickyColor: StickyColor? = nil, title: String? = nil, body: String? = nil) {
        endEditing()
        let defaults = Self.defaultText(for: style)
        let item = BoardItem(
            content: .paper(PaperContent(
                style: style,
                stickyColor: stickyColor ?? StickyColor.allCases.randomElement() ?? .yellow,
                title: title ?? defaults.title,
                body: body ?? defaults.body
            )),
            center: point ?? nextDropPoint(),
            rotation: BoardItem.randomTilt(),
            z: document.board.maxZ + 1,
            pinColor: PinColor.allCases.randomElement() ?? .red
        )
        mutate("Add \(style.displayName)") { $0.items.append(item) }
        selection = [item.id]
        selectedConnectionID = nil
    }

    func addPhotos(_ images: [ImportedImage], at point: CGPoint? = nil) {
        guard !images.isEmpty else { return }
        endEditing()
        let origin = point ?? nextDropPoint()
        var z = document.board.maxZ
        var newItems: [BoardItem] = []
        for (i, image) in images.enumerated() {
            document.storeImage(image.data, id: image.id)
            z += 1
            let squareish = (0.8...1.25).contains(image.aspect)
            let photo = PhotoContent(
                imageID: image.id,
                frame: squareish ? .polaroid : .glossy,
                mount: squareish ? .pushpin : .tape,
                caption: "",
                aspect: image.aspect
            )
            newItems.append(BoardItem(
                content: .photo(photo),
                center: CGPoint(x: origin.x + CGFloat(i) * 40, y: origin.y + CGFloat(i) * 32),
                rotation: BoardItem.randomTilt(),
                z: z,
                pinColor: PinColor.allCases.randomElement() ?? .red
            ))
        }
        mutate(newItems.count == 1 ? "Pin Photo" : "Pin \(newItems.count) Photos") { $0.items.append(contentsOf: newItems) }
        selection = Set(newItems.map(\.id))
        selectedConnectionID = nil
    }

    func importPhotos() {
        Task { @MainActor in
            let images = await ImageImporter.openPanel(attachedTo: window)
            addPhotos(images)
        }
    }

    func replaceImage(for itemID: UUID) {
        Task { @MainActor in
            guard let image = await ImageImporter.openPanel(attachedTo: window).first else { return }
            document.storeImage(image.data, id: image.id)
            mutate("Replace Photo") { board in
                board.updateItem(itemID) { item in
                    item.modifyPhoto {
                        $0.imageID = image.id
                        $0.aspect = image.aspect
                    }
                }
            }
        }
    }

    /// Handles ⌘V on the board. Images become photos; plain text becomes a sticky note.
    @discardableResult
    func pasteFromPasteboard() -> Bool {
        let pasteboard = NSPasteboard.general
        let images = ImageImporter.images(from: pasteboard)
        if !images.isEmpty {
            addPhotos(images)
            return true
        }
        if let text = pasteboard.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            var lines = text.components(separatedBy: .newlines)
            let first = lines.removeFirst()
            if first.count <= 40, !lines.isEmpty {
                addPaper(.sticky, title: first, body: lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
            } else {
                addPaper(.sticky, title: "", body: text)
            }
            return true
        }
        return false
    }

    func handleDrop(_ providers: [NSItemProvider], at location: CGPoint) -> Bool {
        let base = toBoard(location)
        var handled = false
        for (index, provider) in providers.enumerated() {
            let target = CGPoint(x: base.x + CGFloat(index) * 40, y: base.y + CGFloat(index) * 32)
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                handled = true
                _ = provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { [weak self] data, _ in
                    guard let data,
                          let url = URL(dataRepresentation: data, relativeTo: nil),
                          let image = ImageImporter.load(url: url)
                    else { return }
                    Task { @MainActor in self?.addPhotos([image], at: target) }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                handled = true
                _ = provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { [weak self] data, _ in
                    guard let data, let image = ImageImporter.prepare(data) else { return }
                    Task { @MainActor in self?.addPhotos([image], at: target) }
                }
            }
        }
        return handled
    }

    // MARK: - Fonts

    /// Sets (or, with nil, clears back to the board default) the font of the given notes and photos.
    func setFont(_ font: BoardFont?, for ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        mutate("Change Font") { board in
            for id in ids {
                board.updateItem(id) { $0.font = font }
            }
        }
    }

    func setBoardFont(_ font: BoardFont) {
        guard font != document.board.defaultFont else { return }
        mutate("Change Default Font") { $0.font = font }
    }

    func loadSampleMystery() {
        endEditing()
        let sample = SampleCase.makeBoard()
        if document.board.items.isEmpty {
            mutate("Load Sample Mystery") { board in
                board.items = sample.items
                board.connections = sample.connections
                if board.title == Board.empty.title { board.title = sample.title }
            }
        } else {
            // Never clobber an investigation: pin the sample to the right of existing evidence.
            let existing = document.board.contentBounds ?? .zero
            let incoming = sample.contentBounds ?? .zero
            let dx = existing.maxX + 260 - incoming.minX
            let dy = existing.midY - incoming.midY
            let baseZ = document.board.maxZ
            let shifted = sample.items.map { item -> BoardItem in
                var copy = item
                copy.center.x += dx
                copy.center.y += dy
                copy.z += baseZ
                return copy
            }
            mutate("Load Sample Mystery") { board in
                board.items += shifted
                board.connections += sample.connections
            }
        }
        selection = []
        zoomToFit()
    }

    // MARK: - Selection-wide commands

    @discardableResult
    func deleteSelection() -> Bool {
        if let connectionID = selectedConnectionID {
            snip(connectionID, atScreenPoint: nil)
            return true
        }
        guard !selection.isEmpty else { return false }
        let ids = selection
        endEditing()
        mutate(ids.count == 1 ? "Delete Evidence" : "Delete \(ids.count) Items") { $0.removeItems(ids) }
        selection = []
        return true
    }

    func bringToFront(_ ids: Set<UUID>) {
        let base = document.board.maxZ
        let ordered = document.board.itemsByDepth.filter { ids.contains($0.id) }
        mutate("Bring to Front") { board in
            for (i, item) in ordered.enumerated() { board.updateItem(item.id) { $0.z = base + 1 + Double(i) } }
        }
    }

    func sendToBack(_ ids: Set<UUID>) {
        let base = document.board.minZ
        let ordered = document.board.itemsByDepth.filter { ids.contains($0.id) }
        mutate("Send to Back") { board in
            for (i, item) in ordered.enumerated() { board.updateItem(item.id) { $0.z = base - Double(ordered.count) + Double(i) } }
        }
    }

    func applyStamp(text: String, ink: InkColor, to ids: Set<UUID>) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !clean.isEmpty, !ids.isEmpty else { return }
        mutate("Stamp \(clean)") { board in
            for id in ids {
                board.updateItem(id) { $0.stamp = Stamp(text: clean, ink: ink, angle: .random(in: -17 ... -9)) }
            }
        }
    }

    func removeStamp(from ids: Set<UUID>) {
        mutate("Remove Stamp") { board in
            for id in ids { board.updateItem(id) { $0.stamp = nil } }
        }
    }

    func setTheme(_ theme: BoardTheme) {
        mutate("Change Board Theme") { $0.theme = theme }
    }

    func straighten(_ ids: Set<UUID>) {
        mutate("Straighten") { board in
            for id in ids { board.updateItem(id) { $0.rotation = 0 } }
        }
    }

    // MARK: - Inline editing

    func beginEditing(_ item: BoardItem, focus: EditSession.Field) {
        if editing?.itemID == item.id { return }
        endEditing()
        selection = [item.id]
        editing = EditSession(itemID: item.id, title: item.title, body: item.body, caption: item.caption, focus: focus)
    }

    func endEditing() {
        guard let session = editing else { return }
        editing = nil
        mutate("Edit Text") { board in
            board.updateItem(session.itemID) { item in
                if item.isPaper {
                    item.title = session.title
                    item.body = session.body
                } else {
                    item.caption = session.caption
                }
            }
        }
        if let window, window.firstResponder is NSTextView {
            window.makeFirstResponder(nil)
        }
    }

    // MARK: - Spotlight

    func toggleSpotlight() {
        if spotlightActive {
            spotlightFocusToken += 1
        } else {
            spotlightActive = true
            spotlightFocusToken += 1
        }
    }

    func closeSpotlight() {
        spotlightActive = false
        spotlightQuery = ""
    }

    /// `nil` when Spotlight is idle; otherwise the IDs that stay lit.
    func spotlightMatches(in board: Board) -> Set<UUID>? {
        guard spotlightActive else { return nil }
        let query = spotlightQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return nil }
        var ids = Set(board.items.filter { $0.searchableText.localizedCaseInsensitiveContains(query) }.map(\.id))
        for c in board.connections where c.tag?.localizedCaseInsensitiveContains(query) == true {
            ids.insert(c.from)
            ids.insert(c.to)
        }
        return ids
    }

    func isLit(_ connection: Connection, matches: Set<UUID>?) -> Bool {
        guard let matches else { return true }
        return matches.contains(connection.from) || matches.contains(connection.to)
    }

    // MARK: - Keyboard

    /// Returns true if Escape was consumed.
    func handleEscape() -> Bool {
        if lightboxImageID != nil { lightboxImageID = nil; return true }
        if pendingString != nil { pendingString = nil; return true }
        if editing != nil { endEditing(); return true }
        if stringPopover != nil { stringPopover = nil; return true }
        if spotlightActive { closeSpotlight(); return true }
        if connectMode { connectMode = false; return true }
        if !selection.isEmpty || selectedConnectionID != nil {
            selection = []
            selectedConnectionID = nil
            return true
        }
        return false
    }

    func nudgeSelection(dx: CGFloat, dy: CGFloat) {
        let ids = selection
        guard !ids.isEmpty else { return }
        mutate("Nudge", coalesceKey: "nudge-\(ids.hashValue)") { board in
            for id in ids {
                board.updateItem(id) {
                    $0.center.x += dx
                    $0.center.y += dy
                }
            }
        }
    }

    // MARK: - Export

    func export(_ format: ExportFormat, scope: ExportScope) {
        endEditing()
        let board = document.board
        let rect: CGRect
        switch scope {
        case .wholeBoard:
            rect = (board.contentBounds ?? camera.visibleBoardRect(in: viewportSize)).insetBy(dx: -90, dy: -90)
        case .viewport:
            rect = camera.visibleBoardRect(in: viewportSize)
        }
        let panel = NSSavePanel()
        panel.title = format == .png ? "Export Case File as PNG" : "Export Case File as PDF"
        panel.allowedContentTypes = [format == .png ? .png : .pdf]
        panel.canCreateDirectories = true
        let base = board.title.trimmingCharacters(in: .whitespacesAndNewlines)
        panel.nameFieldStringValue = (base.isEmpty ? "Case File" : base) + (scope == .viewport ? " (View)" : "")

        Task { @MainActor in
            let response: NSApplication.ModalResponse
            if let window {
                response = await panel.beginSheetModal(for: window)
            } else {
                response = panel.runModal()
            }
            guard response == .OK, let url = panel.url else { return }
            do {
                try BoardExporter.export(board: board, rect: rect, format: format, to: url) { [weak self] item in
                    self?.image(for: item)
                }
            } catch {
                let alert = NSAlert(error: error)
                if let window { await alert.beginSheetModal(for: window) } else { alert.runModal() }
            }
        }
    }
}
