import AppKit
import SwiftUI

/// Procedurally generated, seamlessly tiling textures. Generated once per launch and cached.
@MainActor
enum Textures {
    /// Size in board points of one background tile.
    static let boardTileSize: CGFloat = 512

    static let cork: NSImage = makeCorkTile()
    static let noir: NSImage = makeNoirTile()
    static let paperGrain: NSImage = makePaperGrain()
    static let distress: NSImage = makeDistressMask()

    static func board(_ theme: BoardTheme) -> NSImage {
        theme == .classicCork ? cork : noir
    }

    // MARK: Drawing helpers

    private static func makeContext(pixels: Int, opaque: Bool) -> CGContext {
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let info = opaque ? CGImageAlphaInfo.noneSkipLast.rawValue : CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: info) else {
            fatalError("Unable to allocate texture context")
        }
        ctx.interpolationQuality = .high
        ctx.setShouldAntialias(true)
        return ctx
    }

    private static func image(from ctx: CGContext, points: CGFloat) -> NSImage {
        guard let cg = ctx.makeImage() else { return NSImage(size: NSSize(width: points, height: points)) }
        return NSImage(cgImage: cg, size: NSSize(width: points, height: points))
    }

    /// Draws an ellipse and its wrap-around copies so the tile is seamless.
    private static func wrappedEllipse(_ ctx: CGContext, center: CGPoint, rx: CGFloat, ry: CGFloat, angle: CGFloat, size: CGFloat) {
        let reach = max(rx, ry) + 1
        var xs: [CGFloat] = [0]
        var ys: [CGFloat] = [0]
        if center.x < reach { xs.append(size) }
        if center.x > size - reach { xs.append(-size) }
        if center.y < reach { ys.append(size) }
        if center.y > size - reach { ys.append(-size) }
        for dx in xs {
            for dy in ys {
                ctx.saveGState()
                ctx.translateBy(x: center.x + dx, y: center.y + dy)
                ctx.rotate(by: angle)
                ctx.fillEllipse(in: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2))
                ctx.restoreGState()
            }
        }
    }

    private static func wrappedLine(_ ctx: CGContext, from a: CGPoint, to b: CGPoint, size: CGFloat) {
        for dx in [-size, 0, size] {
            for dy in [-size, 0, size] {
                let p = CGPoint(x: a.x + dx, y: a.y + dy)
                let q = CGPoint(x: b.x + dx, y: b.y + dy)
                if max(p.x, q.x) < 0 || min(p.x, q.x) > size || max(p.y, q.y) < 0 || min(p.y, q.y) > size { continue }
                ctx.move(to: p)
                ctx.addLine(to: q)
                ctx.strokePath()
            }
        }
    }

    // MARK: Cork

    private static func makeCorkTile() -> NSImage {
        let px = 1024
        let s = CGFloat(px)
        let ctx = makeContext(pixels: px, opaque: true)
        var rng = SplitMix64(seed: 0xC0_4B_2024)

        ctx.setFillColor(CGColor(srgbRed: 0.70, green: 0.52, blue: 0.34, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: s, height: s))

        // Broad mottling so the repeat is less obvious.
        for _ in 0..<70 {
            let tone = CGFloat.random(in: -0.06...0.06, using: &rng)
            ctx.setFillColor(CGColor(srgbRed: 0.70 + tone, green: 0.52 + tone, blue: 0.33 + tone * 0.8, alpha: 0.22))
            let c = CGPoint(x: .random(in: 0..<s, using: &rng), y: .random(in: 0..<s, using: &rng))
            let r = CGFloat.random(in: 40...140, using: &rng)
            wrappedEllipse(ctx, center: c, rx: r, ry: r * .random(in: 0.6...1, using: &rng), angle: .random(in: 0...(.pi), using: &rng), size: s)
        }

        // Cork granules.
        for _ in 0..<5200 {
            let t = CGFloat.random(in: 0...1, using: &rng)
            let r = 0.50 + t * 0.34
            let g = 0.33 + t * 0.34
            let b = 0.18 + t * 0.30
            ctx.setFillColor(CGColor(srgbRed: r, green: g, blue: b, alpha: .random(in: 0.35...0.85, using: &rng)))
            let c = CGPoint(x: .random(in: 0..<s, using: &rng), y: .random(in: 0..<s, using: &rng))
            let rx = CGFloat.random(in: 2.0...7.5, using: &rng)
            wrappedEllipse(ctx, center: c, rx: rx, ry: rx * .random(in: 0.45...1, using: &rng), angle: .random(in: 0...(.pi), using: &rng), size: s)
        }

        // Pits and pores.
        for _ in 0..<1400 {
            ctx.setFillColor(CGColor(srgbRed: 0.28, green: 0.17, blue: 0.09, alpha: .random(in: 0.35...0.75, using: &rng)))
            let c = CGPoint(x: .random(in: 0..<s, using: &rng), y: .random(in: 0..<s, using: &rng))
            let rx = CGFloat.random(in: 0.9...3.2, using: &rng)
            wrappedEllipse(ctx, center: c, rx: rx, ry: rx * .random(in: 0.5...1, using: &rng), angle: .random(in: 0...(.pi), using: &rng), size: s)
        }

        // Fine specks.
        for _ in 0..<9000 {
            let dark = Bool.random(using: &rng)
            if dark {
                ctx.setFillColor(CGColor(srgbRed: 0.36, green: 0.23, blue: 0.13, alpha: .random(in: 0.25...0.6, using: &rng)))
            } else {
                ctx.setFillColor(CGColor(srgbRed: 0.90, green: 0.77, blue: 0.57, alpha: .random(in: 0.2...0.5, using: &rng)))
            }
            let c = CGPoint(x: .random(in: 0..<s, using: &rng), y: .random(in: 0..<s, using: &rng))
            let r = CGFloat.random(in: 0.5...1.6, using: &rng)
            wrappedEllipse(ctx, center: c, rx: r, ry: r, angle: 0, size: s)
        }
        return image(from: ctx, points: boardTileSize)
    }

    // MARK: Noir (dark slate felt)

    private static func makeNoirTile() -> NSImage {
        let px = 1024
        let s = CGFloat(px)
        let ctx = makeContext(pixels: px, opaque: true)
        var rng = SplitMix64(seed: 0x0B_5C_0DE)

        ctx.setFillColor(CGColor(srgbRed: 0.145, green: 0.155, blue: 0.175, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: s, height: s))

        for _ in 0..<60 {
            let tone = CGFloat.random(in: -0.025...0.025, using: &rng)
            ctx.setFillColor(CGColor(srgbRed: 0.15 + tone, green: 0.16 + tone, blue: 0.18 + tone, alpha: 0.35))
            let c = CGPoint(x: .random(in: 0..<s, using: &rng), y: .random(in: 0..<s, using: &rng))
            let r = CGFloat.random(in: 50...160, using: &rng)
            wrappedEllipse(ctx, center: c, rx: r, ry: r * .random(in: 0.6...1, using: &rng), angle: .random(in: 0...(.pi), using: &rng), size: s)
        }

        ctx.setLineCap(.round)
        for _ in 0..<7000 {
            let light = CGFloat.random(in: 0...1, using: &rng) < 0.55
            if light {
                ctx.setStrokeColor(CGColor(srgbRed: 0.30, green: 0.32, blue: 0.36, alpha: .random(in: 0.12...0.35, using: &rng)))
            } else {
                ctx.setStrokeColor(CGColor(srgbRed: 0.06, green: 0.065, blue: 0.075, alpha: .random(in: 0.25...0.5, using: &rng)))
            }
            ctx.setLineWidth(.random(in: 0.6...1.4, using: &rng))
            let a = CGPoint(x: .random(in: 0..<s, using: &rng), y: .random(in: 0..<s, using: &rng))
            let len = CGFloat.random(in: 3...13, using: &rng)
            let angle = CGFloat.random(in: 0...(2 * .pi), using: &rng)
            let b = CGPoint(x: a.x + cos(angle) * len, y: a.y + sin(angle) * len)
            wrappedLine(ctx, from: a, to: b, size: s)
        }

        for _ in 0..<2500 {
            ctx.setFillColor(CGColor(srgbRed: 0.42, green: 0.44, blue: 0.48, alpha: .random(in: 0.08...0.25, using: &rng)))
            let c = CGPoint(x: .random(in: 0..<s, using: &rng), y: .random(in: 0..<s, using: &rng))
            let r = CGFloat.random(in: 0.4...1.2, using: &rng)
            wrappedEllipse(ctx, center: c, rx: r, ry: r, angle: 0, size: s)
        }
        return image(from: ctx, points: boardTileSize)
    }

    // MARK: Paper grain (transparent overlay)

    private static func makePaperGrain() -> NSImage {
        let px = 512
        let s = CGFloat(px)
        let ctx = makeContext(pixels: px, opaque: false)
        var rng = SplitMix64(seed: 0x9A9E_12)
        ctx.clear(CGRect(x: 0, y: 0, width: s, height: s))

        for _ in 0..<9000 {
            let v = CGFloat.random(in: 0.25...0.55, using: &rng)
            ctx.setFillColor(CGColor(srgbRed: v, green: v * 0.9, blue: v * 0.7, alpha: .random(in: 0.04...0.14, using: &rng)))
            let c = CGPoint(x: .random(in: 0..<s, using: &rng), y: .random(in: 0..<s, using: &rng))
            let r = CGFloat.random(in: 0.4...1.3, using: &rng)
            wrappedEllipse(ctx, center: c, rx: r, ry: r, angle: 0, size: s)
        }
        ctx.setLineCap(.round)
        for _ in 0..<500 {
            ctx.setStrokeColor(CGColor(srgbRed: 0.45, green: 0.38, blue: 0.28, alpha: .random(in: 0.04...0.10, using: &rng)))
            ctx.setLineWidth(.random(in: 0.4...0.9, using: &rng))
            let a = CGPoint(x: .random(in: 0..<s, using: &rng), y: .random(in: 0..<s, using: &rng))
            let len = CGFloat.random(in: 4...16, using: &rng)
            let angle = CGFloat.random(in: 0...(2 * .pi), using: &rng)
            wrappedLine(ctx, from: a, to: CGPoint(x: a.x + cos(angle) * len, y: a.y + sin(angle) * len), size: s)
        }
        return image(from: ctx, points: 256)
    }

    // MARK: Distressed ink mask (white = ink kept)

    private static func makeDistressMask() -> NSImage {
        let px = 512
        let s = CGFloat(px)
        let ctx = makeContext(pixels: px, opaque: false)
        var rng = SplitMix64(seed: 0x57A_3B)
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: s, height: s))

        ctx.setBlendMode(.destinationOut)
        for _ in 0..<1800 {
            ctx.setFillColor(CGColor(gray: 0, alpha: .random(in: 0.25...0.95, using: &rng)))
            let c = CGPoint(x: .random(in: 0..<s, using: &rng), y: .random(in: 0..<s, using: &rng))
            let rx = CGFloat.random(in: 0.6...4.5, using: &rng)
            wrappedEllipse(ctx, center: c, rx: rx, ry: rx * .random(in: 0.3...1, using: &rng), angle: .random(in: 0...(.pi), using: &rng), size: s)
        }
        for _ in 0..<40 {
            ctx.setFillColor(CGColor(gray: 0, alpha: .random(in: 0.15...0.4, using: &rng)))
            let c = CGPoint(x: .random(in: 0..<s, using: &rng), y: .random(in: 0..<s, using: &rng))
            let rx = CGFloat.random(in: 8...26, using: &rng)
            wrappedEllipse(ctx, center: c, rx: rx, ry: rx * .random(in: 0.3...0.8, using: &rng), angle: .random(in: 0...(.pi), using: &rng), size: s)
        }
        return image(from: ctx, points: 256)
    }
}

// MARK: - Palette

enum Palette {
    /// Base, shadowed and lit tones of each yarn, as (red, green, blue).
    private static func yarnTones(_ c: YarnColor) -> (base: (Double, Double, Double), dark: (Double, Double, Double), light: (Double, Double, Double)) {
        switch c {
        case .crimson: ((0.76, 0.07, 0.11), (0.38, 0.01, 0.04), (0.97, 0.42, 0.42))
        case .cobalt: ((0.14, 0.31, 0.77), (0.05, 0.12, 0.40), (0.55, 0.69, 1.0))
        case .amber: ((0.96, 0.69, 0.11), (0.58, 0.37, 0.02), (1.0, 0.90, 0.55))
        case .chalk: ((0.93, 0.92, 0.87), (0.60, 0.59, 0.54), (1.0, 1.0, 0.98))
        case .forest: ((0.13, 0.50, 0.24), (0.04, 0.24, 0.10), (0.50, 0.82, 0.55))
        case .violet: ((0.49, 0.24, 0.74), (0.22, 0.08, 0.38), (0.78, 0.60, 0.98))
        case .rose: ((0.93, 0.42, 0.62), (0.58, 0.16, 0.34), (1.0, 0.74, 0.84))
        case .tangerine: ((0.97, 0.47, 0.10), (0.60, 0.22, 0.02), (1.0, 0.74, 0.45))
        case .teal: ((0.06, 0.55, 0.58), (0.01, 0.26, 0.29), (0.45, 0.86, 0.86))
        case .jute: ((0.74, 0.60, 0.40), (0.42, 0.31, 0.17), (0.92, 0.83, 0.64))
        case .jet: ((0.15, 0.15, 0.16), (0.03, 0.03, 0.04), (0.46, 0.46, 0.48))
        }
    }

    private static func color(_ rgb: (Double, Double, Double)) -> Color {
        Color(red: rgb.0, green: rgb.1, blue: rgb.2)
    }

    static func yarn(_ c: YarnColor) -> Color { color(yarnTones(c).base) }

    /// A small round swatch for menus, which can't draw SwiftUI shapes.
    @MainActor static func yarnSwatch(_ c: YarnColor) -> NSImage {
        if let cached = swatchCache[c] { return cached }
        let t = yarnTones(c)
        let image = NSImage(size: NSSize(width: 14, height: 14), flipped: false) { rect in
            let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1))
            NSColor(red: t.base.0, green: t.base.1, blue: t.base.2, alpha: 1).setFill()
            circle.fill()
            NSColor(red: t.dark.0, green: t.dark.1, blue: t.dark.2, alpha: 1).setStroke()
            circle.lineWidth = 1.2
            circle.stroke()
            return true
        }
        swatchCache[c] = image
        return image
    }

    @MainActor private static var swatchCache: [YarnColor: NSImage] = [:]
    static func yarnDark(_ c: YarnColor) -> Color { color(yarnTones(c).dark) }
    static func yarnLight(_ c: YarnColor) -> Color { color(yarnTones(c).light) }

    static func pin(_ c: PinColor) -> Color {
        switch c {
        case .red: Color(red: 0.86, green: 0.12, blue: 0.14)
        case .blue: Color(red: 0.16, green: 0.38, blue: 0.86)
        case .yellow: Color(red: 0.98, green: 0.80, blue: 0.12)
        case .green: Color(red: 0.16, green: 0.66, blue: 0.32)
        case .purple: Color(red: 0.55, green: 0.26, blue: 0.80)
        case .orange: Color(red: 0.98, green: 0.50, blue: 0.10)
        case .black: Color(red: 0.16, green: 0.16, blue: 0.18)
        case .white: Color(red: 0.95, green: 0.95, blue: 0.93)
        }
    }

    /// The pin's plastic in shadow.
    static func pinShade(_ c: PinColor) -> Color {
        switch c {
        case .red: Color(red: 0.48, green: 0.03, blue: 0.06)
        case .blue: Color(red: 0.06, green: 0.15, blue: 0.45)
        case .yellow: Color(red: 0.68, green: 0.47, blue: 0.02)
        case .green: Color(red: 0.05, green: 0.34, blue: 0.14)
        case .purple: Color(red: 0.27, green: 0.09, blue: 0.44)
        case .orange: Color(red: 0.62, green: 0.24, blue: 0.02)
        case .black: Color(red: 0.03, green: 0.03, blue: 0.04)
        case .white: Color(red: 0.62, green: 0.62, blue: 0.60)
        }
    }

    /// The pin's plastic where it catches the light.
    static func pinGleam(_ c: PinColor) -> Color {
        switch c {
        case .red: Color(red: 1.0, green: 0.55, blue: 0.52)
        case .blue: Color(red: 0.60, green: 0.75, blue: 1.0)
        case .yellow: Color(red: 1.0, green: 0.95, blue: 0.62)
        case .green: Color(red: 0.55, green: 0.92, blue: 0.62)
        case .purple: Color(red: 0.82, green: 0.66, blue: 1.0)
        case .orange: Color(red: 1.0, green: 0.80, blue: 0.52)
        case .black: Color(red: 0.58, green: 0.58, blue: 0.62)
        case .white: Color.white
        }
    }

    static func sticky(_ c: StickyColor) -> Color {
        switch c {
        case .yellow: Color(red: 1.0, green: 0.92, blue: 0.47)
        case .mint: Color(red: 0.73, green: 0.95, blue: 0.80)
        case .pink: Color(red: 1.0, green: 0.80, blue: 0.86)
        }
    }

    static func ink(_ c: InkColor) -> Color {
        c == .red ? Color(red: 0.78, green: 0.09, blue: 0.11) : Color(red: 0.10, green: 0.26, blue: 0.66)
    }
}
