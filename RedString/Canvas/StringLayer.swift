import SwiftUI

/// Threads, their hit areas, hanging tags and the click popover.
struct StringLayer: View {
    let board: Board
    let controller: BoardController
    let matches: Set<UUID>?
    let size: CGSize

    var body: some View {
        let transform = controller.camera.transform
        let curves: [UUID: YarnCurve] = Dictionary(uniqueKeysWithValues: board.connections.compactMap { c in
            controller.liveCurve(for: c, in: board).map { (c.id, $0.applying(transform)) }
        })

        ZStack(alignment: .topLeading) {
            TimelineView(.animation(paused: controller.snips.isEmpty)) { timeline in
                Canvas { ctx, _ in
                    draw(in: ctx, curves: curves, now: timeline.date)
                }
            }
            .allowsHitTesting(false)

            ForEach(board.connections) { connection in
                if let curve = curves[connection.id], controller.pendingString == nil {
                    Color.clear
                        .contentShape(curve.path.strokedPath(StrokeStyle(lineWidth: 14, lineCap: .round)))
                        .onTapGesture(coordinateSpace: .named(BoardCanvasView.space)) { point in
                            controller.stringClicked(connection.id, at: point)
                        }
                        .contextMenu { ConnectionContextMenu(connection: connection, controller: controller, curve: curve) }
                        .help("Click to tag or recolor — ⌥-click to snip")
                }
            }

            ForEach(board.connections.filter { $0.trimmedTag != nil }) { connection in
                if let curve = curves[connection.id], let tag = connection.trimmedTag {
                    let mid = curve.midpoint
                    HangingTagView(text: tag, seed: connection.id.seed, selected: controller.selectedConnectionID == connection.id)
                        .fixedSize()
                        .scaleEffect(controller.zoom, anchor: .top)
                        .opacity(controller.isLit(connection, matches: matches) ? 1 : 0.25)
                        .frame(width: 1, height: 1, alignment: .top)
                        .position(mid)
                        .onTapGesture { controller.stringClicked(connection.id, at: mid) }
                        .contextMenu { ConnectionContextMenu(connection: connection, controller: controller, curve: curve) }
                }
            }

            Color.clear
                .frame(width: 2, height: 2)
                .position(controller.stringPopover?.anchor ?? CGPoint(x: -100, y: -100))
                .popover(isPresented: popoverBinding, arrowEdge: .bottom) {
                    if let id = controller.stringPopover?.connectionID {
                        StringPopoverView(connectionID: id, controller: controller)
                    }
                }
                .allowsHitTesting(false)
        }
        .frame(width: size.width, height: size.height)
    }

    private var popoverBinding: Binding<Bool> {
        let controller = controller
        return Binding(
            get: { controller.stringPopover != nil },
            set: { if !$0 { controller.stringPopover = nil } }
        )
    }

    private func draw(in ctx: GraphicsContext, curves: [UUID: YarnCurve], now: Date) {
        let zoom = controller.zoom
        var entries: [(curve: YarnCurve, color: YarnColor, opacity: Double, highlighted: Bool)] = []
        for connection in board.connections {
            guard let curve = curves[connection.id] else { continue }
            entries.append((
                curve,
                connection.color,
                controller.isLit(connection, matches: matches) ? 1 : 0.22,
                connection.id == controller.selectedConnectionID
            ))
        }
        if let pending = controller.pendingString, let from = board.item(pending.fromID) {
            let end = pending.targetID.flatMap { board.item($0) }.map { controller.livePin($0) } ?? pending.point
            let curve = YarnCurve(hanging: controller.livePin(from), to: end, slack: 0.55).applying(controller.camera.transform)
            entries.append((curve, controller.activeYarnColor, 1, pending.targetID != nil))
        }
        let loose = controller.pendingString.map { $0.targetID == nil } ?? false
        YarnRenderer.drawBoardStrings(entries, in: ctx, scale: zoom, lastIsLoose: loose)

        for snip in controller.snips {
            YarnRenderer.drawSnip(snip, now: now, transform: controller.camera.transform, scale: zoom, in: ctx)
        }
    }
}

struct ConnectionContextMenu: View {
    let connection: Connection
    let controller: BoardController
    let curve: YarnCurve

    var body: some View {
        Button("Edit Tag…") { controller.stringClicked(connection.id, at: curve.midpoint) }
        Menu("Thread Color") {
            ForEach(YarnColor.allCases) { color in
                Button {
                    controller.setConnectionColor(connection.id, color)
                } label: {
                    Label {
                        Text("\(color.displayName) — \(color.meaning)")
                    } icon: {
                        Image(nsImage: Palette.yarnSwatch(color))
                    }
                }
            }
        }
        Divider()
        Button("Snip Thread", role: .destructive) {
            controller.snip(connection.id, atScreenPoint: curve.midpoint)
        }
    }
}

struct StringPopoverView: View {
    let connectionID: UUID
    let controller: BoardController

    var body: some View {
        let connection = controller.board.connection(connectionID)
        VStack(alignment: .leading, spacing: 12) {
            Label("Thread", systemImage: "point.3.connected.trianglepath.dotted")
                .font(.headline)
            TextField(
                "Hanging tag — e.g. “Seen together 11:40 PM”",
                text: controller.connectionBinding(connectionID, \.tagText, fallback: "", actionName: "Edit Tag")
            )
            .textFieldStyle(.roundedBorder)
            .frame(width: 280)
            .onSubmit { controller.stringPopover = nil }

            YarnColorPicker(selection: connection?.color ?? .crimson) { color in
                controller.setConnectionColor(connectionID, color)
            }

            HStack {
                if connection?.trimmedTag != nil {
                    Button("Remove Tag") {
                        controller.mutate("Remove Tag") { $0.updateConnection(connectionID) { $0.tag = nil } }
                    }
                }
                Spacer()
                Button(role: .destructive) {
                    controller.snip(connectionID, atScreenPoint: controller.stringPopover?.anchor)
                } label: {
                    Label("Snip Thread", systemImage: "scissors")
                }
                .keyboardShortcut(.delete, modifiers: [.command])
            }
            Text("Tip: ⌥-click any thread to snip it instantly.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
    }
}

/// Yarn swatches with their case-board meaning.
struct YarnColorPicker: View {
    let selection: YarnColor
    let onSelect: (YarnColor) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(28), spacing: 6), count: 6), alignment: .leading, spacing: 6) {
                ForEach(YarnColor.allCases) { color in
                    Button {
                        onSelect(color)
                    } label: {
                        ZStack {
                            Circle()
                                .fill(Palette.yarn(color))
                                .overlay(
                                    Circle().fill(RadialGradient(
                                        colors: [Palette.yarnLight(color).opacity(0.7), .clear],
                                        center: UnitPoint(x: 0.32, y: 0.28), startRadius: 0, endRadius: 11
                                    ))
                                )
                                .overlay(Circle().strokeBorder(Palette.yarnDark(color), lineWidth: 1.5))
                                .frame(width: 22, height: 22)
                            if color == selection {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 10, weight: .heavy))
                                    .foregroundStyle(color.isLight ? Color.black : Color.white)
                            }
                        }
                        .padding(3)
                        .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: color == selection ? 2 : 0))
                    }
                    .buttonStyle(.plain)
                    .help("\(color.displayName) — \(color.meaning)")
                }
            }
            Text("\(selection.displayName) · \(selection.meaning)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
