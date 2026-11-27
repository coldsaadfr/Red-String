import SwiftUI

/// Corner overview of the whole case. Click or drag to fly the viewport.
struct MiniMapView: View {
    let board: Board
    let controller: BoardController

    @State private var frozenWorld: CGRect?

    static let mapSize = CGSize(width: 220, height: 148)

    var body: some View {
        let world = frozenWorld ?? worldRect()
        let map = Mapping(world: world, size: Self.mapSize)

        Canvas { ctx, _ in
            ctx.fill(
                Path(roundedRect: CGRect(origin: .zero, size: Self.mapSize), cornerRadius: 10),
                with: .color(board.theme == .classicCork ? Color(red: 0.62, green: 0.46, blue: 0.3).opacity(0.55) : Color(red: 0.15, green: 0.16, blue: 0.18).opacity(0.75))
            )

            for connection in board.connections {
                guard let a = board.item(connection.from), let b = board.item(connection.to) else { continue }
                var path = Path()
                path.move(to: map.point(controller.livePin(a)))
                path.addLine(to: map.point(controller.livePin(b)))
                ctx.stroke(path, with: .color(Palette.yarn(connection.color)), lineWidth: 1.2)
            }

            for item in board.itemsByDepth {
                let r = item.boundingRect(center: controller.liveCenter(item), rotation: controller.liveRotation(item))
                let rect = map.rect(r)
                let selected = controller.selection.contains(item.id)
                ctx.fill(Path(rect), with: .color(fill(for: item)))
                ctx.stroke(Path(rect), with: .color(selected ? Color.accentColor : Color.black.opacity(0.35)), lineWidth: selected ? 1.5 : 0.5)
            }

            let visible = map.rect(controller.camera.visibleBoardRect(in: controller.viewportSize))
            ctx.fill(Path(roundedRect: visible, cornerRadius: 2), with: .color(Color.white.opacity(0.14)))
            ctx.stroke(Path(roundedRect: visible, cornerRadius: 2), with: .color(Color.white.opacity(0.9)), lineWidth: 1.4)
        }
        .frame(width: Self.mapSize.width, height: Self.mapSize.height)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding(5)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.white.opacity(0.18)))
        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let frozen = frozenWorld ?? world
                    if frozenWorld == nil { frozenWorld = frozen }
                    let m = Mapping(world: frozen, size: Self.mapSize)
                    let local = CGPoint(x: value.location.x - 5, y: value.location.y - 5)
                    controller.centerOn(m.boardPoint(local))
                }
                .onEnded { _ in frozenWorld = nil }
        )
        .help("Mini-Map — click or drag to navigate")
    }

    private func worldRect() -> CGRect {
        let visible = controller.camera.visibleBoardRect(in: controller.viewportSize)
        let content = board.contentBounds.map { $0.union(visible) } ?? visible
        return content.insetBy(dx: -140, dy: -140)
    }

    private func fill(for item: BoardItem) -> Color {
        switch item.content {
        case .paper(let p):
            switch p.style {
            case .typewriter: Color(red: 0.95, green: 0.92, blue: 0.83)
            case .legalPad: Color(red: 0.99, green: 0.93, blue: 0.55)
            case .indexCard: Color.white
            case .sticky: Palette.sticky(p.stickyColor)
            }
        case .photo(let p):
            p.frame == .polaroid ? Color(white: 0.9) : Color(white: 0.35)
        }
    }

    private struct Mapping {
        let world: CGRect
        let scale: CGFloat
        let offset: CGPoint

        init(world: CGRect, size: CGSize) {
            self.world = world
            let s = min(size.width / max(world.width, 1), size.height / max(world.height, 1))
            scale = s
            offset = CGPoint(x: (size.width - world.width * s) / 2, y: (size.height - world.height * s) / 2)
        }

        func point(_ p: CGPoint) -> CGPoint {
            CGPoint(x: (p.x - world.minX) * scale + offset.x, y: (p.y - world.minY) * scale + offset.y)
        }

        func rect(_ r: CGRect) -> CGRect {
            let o = point(r.origin)
            return CGRect(x: o.x, y: o.y, width: r.width * scale, height: r.height * scale)
        }

        func boardPoint(_ local: CGPoint) -> CGPoint {
            CGPoint(x: (local.x - offset.x) / scale + world.minX, y: (local.y - offset.y) / scale + world.minY)
        }
    }
}
