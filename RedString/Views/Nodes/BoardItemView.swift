import SwiftUI

/// Pure visual of a board item at its natural size. Used by the live board and by exports.
struct ItemVisual: View {
    let item: BoardItem
    let image: NSImage?
    var hideText = false

    @Environment(\.boardFont) private var boardFont

    var body: some View {
        let font = item.font ?? boardFont
        Group {
            switch item.content {
            case .paper(let paper):
                PaperView(paper: paper, seed: item.id.seed, font: font, hideText: hideText)
            case .photo(let photo):
                PhotoView(photo: photo, image: image, seed: item.id.seed, font: font, hideCaption: hideText)
            }
        }
        .frame(width: item.size.width, height: item.size.height)
        .overlay(alignment: .bottomTrailing) {
            if let stamp = item.stamp {
                StampView(stamp: stamp, maxWidth: item.size.width * 0.8)
                    .rotationEffect(.degrees(stamp.angle))
                    .padding(.bottom, item.size.height * 0.12)
                    .padding(.trailing, 12)
            }
        }
    }
}

extension View {
    /// Directional two-layer drop shadow (key light from the upper left). Lifted items cast a deeper, softer shadow.
    func boardShadow(lifted: Bool) -> some View {
        compositingGroup()
            .shadow(color: .black.opacity(lifted ? 0.2 : 0.32), radius: lifted ? 4 : 1.2, x: lifted ? 3 : 1, y: lifted ? 5 : 2)
            .shadow(color: .black.opacity(lifted ? 0.32 : 0.22), radius: lifted ? 22 : 7, x: lifted ? 13 : 4, y: lifted ? 24 : 8)
    }
}

/// Interactive wrapper: positioning, lift, selection, gestures and context menu.
struct BoardItemView: View {
    let item: BoardItem
    let image: NSImage?
    let controller: BoardController
    let dimmed: Bool
    let highlighted: Bool

    @State private var landed = false

    var body: some View {
        let id = item.id
        let lifted = controller.draggingIDs.contains(id)
        let selected = controller.selection.contains(id)
        let isEditing = controller.editing?.itemID == id
        let zoom = controller.zoom
        let showHandle = selected && controller.selection.count == 1 && !isEditing && !lifted

        ItemVisual(item: item, image: image, hideText: isEditing)
            .overlay {
                if selected || highlighted {
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(
                            selected ? Color.accentColor : Color.yellow.opacity(0.95),
                            style: StrokeStyle(lineWidth: max(2 / zoom, 1.5), dash: selected ? [] : [6 / zoom, 4 / zoom])
                        )
                        .padding(-6)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .topTrailing) {
                if showHandle {
                    RotationHandle(item: item, controller: controller)
                        .offset(x: 24, y: -24)
                }
            }
            .rotationEffect(.degrees(controller.liveRotation(item)))
            .boardShadow(lifted: lifted)
            .shadow(color: highlighted ? Color.yellow.opacity(0.55) : .clear, radius: 16)
            .scaleEffect(lifted ? 1.03 : (landed ? 1 : 1.18))
            .opacity(landed ? 1 : 0)
            .animation(.spring(response: 0.26, dampingFraction: 0.68), value: lifted)
            .animation(.easeInOut(duration: 0.22), value: isEditing)
            .scaleEffect(zoom)
            .opacity(dimmed ? 0.25 : 1)
            .position(controller.toScreen(controller.liveCenter(item)))
            .gesture(dragGesture, including: isEditing ? .subviews : .all)
            .onHover { inside in
                if inside {
                    controller.hoveredItemID = id
                } else if controller.hoveredItemID == id {
                    controller.hoveredItemID = nil
                }
            }
            .contextMenu { ItemContextMenu(item: item, controller: controller) }
            .onAppear {
                withAnimation(.spring(response: 0.42, dampingFraction: 0.6)) { landed = true }
            }
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(BoardCanvasView.space))
            .onChanged { value in
                controller.itemDragChanged(item, start: value.startLocation, location: value.location, translation: value.translation)
            }
            .onEnded { _ in
                controller.itemDragEnded(item)
            }
    }
}

struct RotationHandle: View {
    let item: BoardItem
    let controller: BoardController

    var body: some View {
        Image(systemName: "arrow.clockwise")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(Circle().fill(Color.accentColor))
            .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
            .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
            .contentShape(Circle())
            .scaleEffect(1 / max(controller.zoom, 0.01))
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .named(BoardCanvasView.space))
                    .onChanged { value in
                        controller.rotationDragChanged(item, start: value.startLocation, location: value.location)
                    }
                    .onEnded { _ in
                        controller.rotationDragEnded()
                    }
            )
            .help("Drag to rotate — hold ⇧ to snap to 15°")
    }
}

struct ItemContextMenu: View {
    let item: BoardItem
    let controller: BoardController

    private var targets: Set<UUID> {
        controller.selection.contains(item.id) ? controller.selection : [item.id]
    }

    var body: some View {
        switch item.content {
        case .paper:
            Button("Edit Text") { controller.beginEditing(item, focus: .body) }
            Menu("Paper Style") {
                ForEach(PaperStyle.allCases) { style in
                    Button(style.displayName) {
                        controller.mutate("Change Paper Style") { $0.updateItem(item.id) { $0.paperStyle = style } }
                    }
                }
            }
        case .photo(let photo):
            if let imageID = photo.imageID {
                Button("View Full Size") { controller.lightboxImageID = imageID }
            }
            if photo.frame == .polaroid {
                Button("Edit Caption") { controller.beginEditing(item, focus: .caption) }
            }
            Button(photo.imageID == nil ? "Choose Photo…" : "Replace Photo…") { controller.replaceImage(for: item.id) }
            Menu("Frame") {
                ForEach(PhotoFrame.allCases) { frame in
                    Button(frame.displayName) {
                        controller.mutate("Change Frame") { $0.updateItem(item.id) { $0.photoFrame = frame } }
                    }
                }
            }
        }
        Menu(item.isPaper ? "Font" : "Caption Font") {
            FontMenuItems(selection: item.font, boardDefault: controller.board.defaultFont) { font in
                controller.setFont(font, for: targets)
            }
        }
        Divider()
        Menu("Stamp") {
            ForEach(Stamp.presets, id: \.self) { text in
                Button(text) { controller.applyStamp(text: text, ink: .red, to: targets) }
            }
            if item.stamp != nil {
                Divider()
                Button("Remove Stamp") { controller.removeStamp(from: targets) }
            }
        }
        Button("Start Thread From Here") {
            controller.connectMode = true
            controller.selection = [item.id]
        }
        Divider()
        Button("Bring to Front") { controller.bringToFront(targets) }
        Button("Send to Back") { controller.sendToBack(targets) }
        Button("Straighten") { controller.straighten(targets) }
        Divider()
        Button("Delete", role: .destructive) {
            controller.selection = targets
            controller.deleteSelection()
        }
    }
}
