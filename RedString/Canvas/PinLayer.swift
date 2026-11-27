import SwiftUI

/// Pushpins sit above the yarn so threads look tied beneath the pin heads.
/// Dragging from a pin stretches a new thread; hovering an item highlights its pin.
struct PinLayer: View {
    let board: Board
    let controller: BoardController
    let matches: Set<UUID>?
    let size: CGSize

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(board.items) { item in
                PinHandle(
                    item: item,
                    controller: controller,
                    dimmed: matches.map { !$0.contains(item.id) } ?? false
                )
            }
        }
        .frame(width: size.width, height: size.height)
    }
}

private struct PinHandle: View {
    let item: BoardItem
    let controller: BoardController
    let dimmed: Bool

    var body: some View {
        let id = item.id
        let pending = controller.pendingString
        let highlighted = controller.hoveredItemID == id
            || controller.hoveredPinID == id
            || pending?.fromID == id
            || pending?.targetID == id
            || (controller.connectMode && controller.hoveredItemID == nil && pending == nil && controller.selection.contains(id))
        let zoom = controller.zoom
        let lift: CGFloat = controller.draggingIDs.contains(id) ? 1.03 : 1
        let hit = max(30 * zoom, 22)

        PushpinView(color: item.pinColor, highlighted: highlighted, size: 19)
            .animation(.spring(response: 0.25, dampingFraction: 0.55), value: highlighted)
            .scaleEffect(zoom * lift)
            .frame(width: hit, height: hit)
            .contentShape(Circle())
            .opacity(dimmed ? 0.25 : 1)
            .position(controller.toScreen(controller.livePin(item)))
            .onHover { inside in
                if inside {
                    if controller.hoveredPinID != id {
                        controller.hoveredPinID = id
                        NSCursor.crosshair.push()
                    }
                } else if controller.hoveredPinID == id {
                    controller.hoveredPinID = nil
                    NSCursor.pop()
                }
            }
            .gesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .named(BoardCanvasView.space))
                    .onChanged { value in controller.pinDragChanged(item, location: value.location) }
                    .onEnded { _ in controller.pinDragEnded() }
            )
            .onTapGesture {
                controller.endEditing()
                controller.selectedConnectionID = nil
                controller.selection = [id]
            }
            .help("Drag to another pin to tie a thread")
    }
}
