import SwiftUI

/// The infinite board surface: a procedural texture tiled in board space so it pans and zooms with the evidence.
struct CorkBackgroundView: View {
    let theme: BoardTheme
    let camera: Camera

    var body: some View {
        Canvas { ctx, size in
            Self.drawTiles(in: ctx, size: size, theme: theme, camera: camera)
        }
    }

    static func drawTiles(in ctx: GraphicsContext, size: CGSize, theme: BoardTheme, camera: Camera) {
        let tile = ctx.resolve(Image(nsImage: Textures.board(theme)))
        let t = Textures.boardTileSize * camera.zoom
        guard t > 1 else { return }
        var x0 = camera.pan.x.truncatingRemainder(dividingBy: t)
        if x0 > 0 { x0 -= t }
        var y0 = camera.pan.y.truncatingRemainder(dividingBy: t)
        if y0 > 0 { y0 -= t }
        var y = y0
        while y < size.height {
            var x = x0
            while x < size.width {
                // A hair of overlap hides seams at fractional zoom levels.
                ctx.draw(tile, in: CGRect(x: x, y: y, width: t + 0.75, height: t + 0.75))
                x += t
            }
            y += t
        }
    }
}

/// Screen-space lighting: a soft key light from the upper left plus an edge vignette.
struct BoardLightingView: View {
    let theme: BoardTheme

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                LinearGradient(
                    colors: [Color.white.opacity(theme == .classicCork ? 0.08 : 0.05), .clear, Color.black.opacity(0.10)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [.clear, Color.black.opacity(theme == .classicCork ? 0.42 : 0.6)],
                    center: .center,
                    startRadius: min(w, h) * 0.38,
                    endRadius: max(w, h) * 0.78
                )
                Rectangle()
                    .strokeBorder(Color.black.opacity(0.35), lineWidth: 18)
                    .blur(radius: 18)
            }
        }
        .allowsHitTesting(false)
    }
}
