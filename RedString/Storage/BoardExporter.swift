import AppKit
import SwiftUI

enum ExportError: LocalizedError {
    case renderFailed
    case encodeFailed

    var errorDescription: String? {
        switch self {
        case .renderFailed: "The case file couldn't be rendered."
        case .encodeFailed: "The case file couldn't be encoded."
        }
    }
}

/// Renders a static copy of the board to PNG or PDF using `ImageRenderer`.
@MainActor
enum BoardExporter {
    static func export(board: Board, rect: CGRect, format: ExportFormat, to url: URL, image: (BoardItem) -> NSImage?) throws {
        var images: [UUID: NSImage] = [:]
        for item in board.items {
            if let img = image(item) { images[item.id] = img }
        }
        let view = ExportBoardView(board: board, rect: rect, images: images)
        let renderer = ImageRenderer(content: view)
        renderer.proposedSize = ProposedViewSize(rect.size)

        switch format {
        case .png:
            let longest = max(rect.width, rect.height)
            renderer.scale = max(0.5, min(3, 12_000 / max(longest, 1)))
            guard let cg = renderer.cgImage else { throw ExportError.renderFailed }
            let rep = NSBitmapImageRep(cgImage: cg)
            guard let data = rep.representation(using: .png, properties: [:]) else { throw ExportError.encodeFailed }
            try data.write(to: url, options: .atomic)

        case .pdf:
            var success = false
            renderer.render { size, draw in
                var box = CGRect(origin: .zero, size: size)
                guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
                ctx.beginPDFPage(nil)
                draw(ctx)
                ctx.endPDFPage()
                ctx.closePDF()
                success = true
            }
            if !success { throw ExportError.renderFailed }
        }
    }
}

/// Non-interactive board composition at 1:1 scale for the given board rectangle.
struct ExportBoardView: View {
    let board: Board
    let rect: CGRect
    let images: [UUID: NSImage]

    var body: some View {
        let camera = Camera(zoom: 1, pan: CGPoint(x: -rect.minX, y: -rect.minY))
        let curves: [(Connection, YarnCurve)] = board.connections.compactMap { c in
            guard let a = board.item(c.from), let b = board.item(c.to) else { return nil }
            return (c, YarnCurve(hanging: a.pinPoint(), to: b.pinPoint()).applying(camera.transform))
        }

        ZStack(alignment: .topLeading) {
            Canvas { ctx, size in
                CorkBackgroundView.drawTiles(in: ctx, size: size, theme: board.theme, camera: camera)
            }

            ZStack(alignment: .topLeading) {
                ForEach(board.itemsByDepth) { item in
                    ItemVisual(item: item, image: images[item.id])
                        .rotationEffect(.degrees(item.rotation))
                        .boardShadow(lifted: false)
                        .position(camera.toScreen(item.center))
                }
            }
            .frame(width: rect.width, height: rect.height)

            Canvas { ctx, _ in
                YarnRenderer.drawBoardStrings(curves.map { ($0.1, $0.0.color, 1, false) }, in: ctx, scale: 1)
            }

            ForEach(curves, id: \.0.id) { connection, curve in
                if let tag = connection.trimmedTag {
                    HangingTagView(text: tag, seed: connection.id.seed)
                        .fixedSize()
                        .frame(width: 1, height: 1, alignment: .top)
                        .position(curve.midpoint)
                }
            }

            ForEach(board.items) { item in
                PushpinView(color: item.pinColor, size: 19)
                    .position(camera.toScreen(item.pinPoint()))
            }

            BoardLightingView(theme: board.theme)

            Text(board.title.uppercased())
                .font(board.defaultFont == .paperOriginals ? .custom("Courier New Bold", size: 15) : board.defaultFont.font(size: 14, bold: true))
                .kerning(2)
                .foregroundStyle(Color(red: 0.15, green: 0.13, blue: 0.12))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color(red: 0.96, green: 0.93, blue: 0.84))
                .boardShadow(lifted: false)
                .padding(20)
        }
        .frame(width: rect.width, height: rect.height)
        .clipped()
        .environment(\.boardFont, board.defaultFont)
    }
}
