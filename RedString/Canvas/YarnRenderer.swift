import SwiftUI

/// Draws plied yarn with a cast shadow. All curves passed in are already in screen space;
/// `scale` is the current zoom so thickness tracks the board.
///
/// The look is built up in layers, light coming from the upper left like the board lighting:
/// a soft shadow that converges on the pins (the thread is tied flat at its ends and floats in
/// the middle), a dark outline, the dyed body, a lit core, the grooves and lit bumps of two
/// twisted plies, a few stray fibres, and a short knotted tail under each pushpin.
enum YarnRenderer {
    static let baseWidth: CGFloat = 3.0

    static func width(scale: CGFloat) -> CGFloat {
        max(baseWidth * scale, 1.15)
    }

    // MARK: Shadows

    /// The shadow of a hanging thread: close to the thread at the pins, further away mid-span.
    static func shadowCurve(_ curve: YarnCurve, near: CGVector, far: CGVector) -> YarnCurve {
        YarnCurve(
            start: CGPoint(x: curve.start.x + near.dx, y: curve.start.y + near.dy),
            c1: CGPoint(x: curve.c1.x + far.dx, y: curve.c1.y + far.dy),
            c2: CGPoint(x: curve.c2.x + far.dx, y: curve.c2.y + far.dy),
            end: CGPoint(x: curve.end.x + near.dx, y: curve.end.y + near.dy)
        )
    }

    /// Shadows are drawn as blurred layers so overlapping threads don't double up.
    static func drawShadows(_ curves: [(curve: YarnCurve, opacity: Double)], in context: GraphicsContext, scale: CGFloat) {
        guard !curves.isEmpty else { return }
        let w = width(scale: scale)

        // Soft, distant shadow.
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: max(3.4 * scale, 1)))
            for entry in curves {
                let shadow = shadowCurve(
                    entry.curve,
                    near: CGVector(dx: 1.5 * scale, dy: 2.5 * scale),
                    far: CGVector(dx: 6 * scale, dy: 13 * scale)
                )
                layer.stroke(shadow.path, with: .color(.black.opacity(0.26 * entry.opacity)), style: StrokeStyle(lineWidth: w * 1.3, lineCap: .round))
            }
        }
        // Tight contact shadow.
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: max(1.1 * scale, 0.5)))
            for entry in curves {
                let shadow = shadowCurve(
                    entry.curve,
                    near: CGVector(dx: 0.6 * scale, dy: 1 * scale),
                    far: CGVector(dx: 2.4 * scale, dy: 5 * scale)
                )
                layer.stroke(shadow.path, with: .color(.black.opacity(0.24 * entry.opacity)), style: StrokeStyle(lineWidth: w * 0.85, lineCap: .round))
            }
        }
    }

    // MARK: Yarn

    static func drawYarn(
        _ curve: YarnCurve,
        color: YarnColor,
        in context: GraphicsContext,
        scale: CGFloat,
        opacity: Double = 1,
        highlighted: Bool = false,
        seed: UInt64 = 0,
        tails: Bool = false
    ) {
        var ctx = context
        ctx.opacity = opacity
        let w = width(scale: scale)
        let path = curve.path
        let dark = Palette.yarnDark(color)
        let base = Palette.yarn(color)
        let light = Palette.yarnLight(color)

        if highlighted {
            ctx.stroke(path, with: .color(light.opacity(0.45)), style: StrokeStyle(lineWidth: w * 3.6, lineCap: .round))
            ctx.stroke(path, with: .color(Color.white.opacity(0.35)), style: StrokeStyle(lineWidth: w * 2.2, lineCap: .round))
        }

        if tails, w > 1.4 {
            drawTail(curve, atStart: true, color: color, in: ctx, width: w, seed: seed)
            drawTail(curve, atStart: false, color: color, in: ctx, width: w, seed: seed &+ 7)
        }

        // Body: outline, dyed fibre, and a lit core toward the light.
        ctx.stroke(path, with: .color(dark), style: StrokeStyle(lineWidth: w, lineCap: .round))
        ctx.stroke(path, with: .color(base), style: StrokeStyle(lineWidth: w * 0.74, lineCap: .round))
        ctx.stroke(
            curve.offsetBy(dx: -w * 0.08, dy: -w * 0.14).path,
            with: .color(light.opacity(0.32)),
            style: StrokeStyle(lineWidth: w * 0.26, lineCap: .round)
        )

        // Two twisted plies: dark grooves between them, a lit bump on each.
        if w > 1.7 {
            let plies = plyPaths(curve, width: w)
            ctx.stroke(plies.grooves, with: .color(dark.opacity(0.78)), style: StrokeStyle(lineWidth: max(w * 0.17, 0.45), lineCap: .round))
            ctx.stroke(plies.bumps, with: .color(light.opacity(0.6)), style: StrokeStyle(lineWidth: max(w * 0.2, 0.45), lineCap: .round))
        }

        // Stray fibres, only once the thread is big enough to show them.
        if w > 2.6 {
            ctx.stroke(fuzzPath(curve, width: w, seed: seed), with: .color(light.opacity(0.55)), style: StrokeStyle(lineWidth: max(w * 0.07, 0.35), lineCap: .round))
        }
    }

    /// Plied-yarn pattern: an S-twist groove every `spacing` points, with a short highlight on
    /// the lit side of each ply between grooves.
    static func plyPaths(_ curve: YarnCurve, width w: CGFloat) -> (grooves: Path, bumps: Path) {
        let spacing = max(w * 1.05, 1.8)
        let count = min(Int(curve.length / spacing), 2000)
        var grooves = Path()
        var bumps = Path()
        guard count > 1 else { return (grooves, bumps) }
        for i in 0..<count {
            let t = (CGFloat(i) + 0.5) / CGFloat(count)
            let p = curve.point(at: t)
            let tan = curve.tangent(at: t)
            let len = max(hypot(tan.dx, tan.dy), 0.0001)
            let ux = tan.dx / len
            let uy = tan.dy / len
            // The normal pointing toward the light (upward on screen).
            var nx = -uy
            var ny = ux
            if ny > 0 { nx = -nx; ny = -ny }

            let half = w * 0.44
            let lean = w * 0.34
            grooves.move(to: CGPoint(x: p.x - nx * half - ux * lean, y: p.y - ny * half - uy * lean))
            grooves.addLine(to: CGPoint(x: p.x + nx * half + ux * lean, y: p.y + ny * half + uy * lean))

            // The ply bump sits half a twist further along, nudged toward the light.
            let b = CGPoint(x: p.x + ux * spacing * 0.5 + nx * w * 0.14, y: p.y + uy * spacing * 0.5 + ny * w * 0.14)
            let bh = w * 0.2
            let bl = w * 0.16
            bumps.move(to: CGPoint(x: b.x - nx * bh - ux * bl, y: b.y - ny * bh - uy * bl))
            bumps.addLine(to: CGPoint(x: b.x + nx * bh * 0.4 + ux * bl * 0.4, y: b.y + ny * bh * 0.4 + uy * bl * 0.4))
        }
        return (grooves, bumps)
    }

    /// A sparse scatter of short, curling fibres along the edges. Positions are tied to the curve
    /// parameter, so they stay put as the thread moves.
    static func fuzzPath(_ curve: YarnCurve, width w: CGFloat, seed: UInt64) -> Path {
        var rng = SplitMix64(seed: seed &+ 0xF00D)
        let count = min(Int(curve.length / (w * 5.5)), 400)
        var path = Path()
        guard count > 0 else { return path }
        for _ in 0..<count {
            let t = CGFloat.random(in: 0.04...0.96, using: &rng)
            let side: CGFloat = Bool.random(using: &rng) ? 1 : -1
            let p = curve.point(at: t)
            let tan = curve.tangent(at: t)
            let len = max(hypot(tan.dx, tan.dy), 0.0001)
            let ux = tan.dx / len
            let uy = tan.dy / len
            let nx = -uy * side
            let ny = ux * side
            let reach = w * CGFloat.random(in: 0.5...1.25, using: &rng)
            let along = w * CGFloat.random(in: -0.9...0.9, using: &rng)
            let root = CGPoint(x: p.x + nx * w * 0.42, y: p.y + ny * w * 0.42)
            let tip = CGPoint(x: root.x + nx * reach + ux * along, y: root.y + ny * reach + uy * along)
            let bend = CGPoint(x: (root.x + tip.x) / 2 + ux * reach * 0.5, y: (root.y + tip.y) / 2 + uy * reach * 0.5)
            path.move(to: root)
            path.addQuadCurve(to: tip, control: bend)
        }
        return path
    }

    /// The loose end left over after tying the thread round a pin: a short tail that hangs
    /// down, away from the thread, and finishes in a few frayed fibres.
    static func drawTail(_ curve: YarnCurve, atStart: Bool, color: YarnColor, in context: GraphicsContext, width w: CGFloat, seed: UInt64) {
        var rng = SplitMix64(seed: seed &+ 0x7A11)
        let anchor = atStart ? curve.start : curve.end
        let toward = atStart ? curve.c1 : curve.c2
        let away: CGFloat = toward.x >= anchor.x ? -1 : 1
        let length = w * CGFloat.random(in: 3.2...4.4, using: &rng)
        let swing = CGFloat.random(in: 0.25...0.6, using: &rng) * away
        let tip = CGPoint(x: anchor.x + swing * length, y: anchor.y + length)
        let control = CGPoint(x: anchor.x + swing * length * 1.4, y: anchor.y + length * 0.35)
        var tail = Path()
        tail.move(to: anchor)
        tail.addQuadCurve(to: tip, control: control)

        context.stroke(tail.offsetBy(dx: w * 0.5, dy: w * 0.9), with: .color(.black.opacity(0.22)), style: StrokeStyle(lineWidth: w * 0.8, lineCap: .round))
        context.stroke(tail, with: .color(Palette.yarnDark(color)), style: StrokeStyle(lineWidth: w * 0.88, lineCap: .round))
        context.stroke(tail, with: .color(Palette.yarn(color)), style: StrokeStyle(lineWidth: w * 0.62, lineCap: .round))
        drawFray(at: tip, direction: CGVector(dx: swing * 0.6, dy: 1), color: color, in: context, width: w)
    }

    static func drawFray(at tip: CGPoint, direction: CGVector, color: YarnColor, in context: GraphicsContext, width w: CGFloat) {
        let base = atan2(direction.dy, direction.dx)
        var fray = Path()
        for k in -1...1 {
            let a = base + Double(k) * 0.5
            let reach = w * (k == 0 ? 1.6 : 1.2)
            fray.move(to: tip)
            fray.addQuadCurve(
                to: CGPoint(x: tip.x + cos(a) * reach, y: tip.y + sin(a) * reach),
                control: CGPoint(x: tip.x + cos(a - 0.3) * reach * 0.6, y: tip.y + sin(a - 0.3) * reach * 0.6)
            )
        }
        context.stroke(fray, with: .color(Palette.yarn(color)), style: StrokeStyle(lineWidth: max(w * 0.22, 0.45), lineCap: .round))
        context.stroke(fray, with: .color(Palette.yarnLight(color).opacity(0.5)), style: StrokeStyle(lineWidth: max(w * 0.09, 0.3), lineCap: .round))
    }

    // MARK: Snip

    /// A severed thread whipping back toward both pins.
    static func drawSnip(_ snip: SnipAnimation, now: Date, transform: CGAffineTransform, scale: CGFloat, in context: GraphicsContext) {
        let p = min(max(now.timeIntervalSince(snip.start) / SnipAnimation.duration, 0), 1)
        let ease = 1 - pow(1 - p, 4)
        let whip = sin(p * .pi * 2.2) * (1 - p) * 14
        let fade = 1 - pow(p, 2.2)
        let (left, right) = snip.curve.split(at: snip.cutT)

        for (half, anchorAtStart) in [(left, true), (right, false)] {
            let anchor = anchorAtStart ? half.start : half.end
            let free = anchorAtStart ? half.end : half.start
            let pulled = CGPoint(
                x: free.x + (anchor.x - free.x) * ease * 0.86,
                y: free.y + (anchor.y - free.y) * ease * 0.86 + 34 * sin(p * .pi) + whip
            )
            let curve = YarnCurve(hanging: anchor, to: pulled, slack: 1 + p * 0.8).applying(transform)
            drawYarn(curve, color: snip.color, in: context, scale: scale, opacity: fade)

            var ctx = context
            ctx.opacity = fade
            let tip = anchorAtStart ? curve.end : curve.start
            let from = anchorAtStart ? curve.c2 : curve.c1
            drawFray(at: tip, direction: CGVector(dx: tip.x - from.x, dy: tip.y - from.y), color: snip.color, in: ctx, width: width(scale: scale))
        }
    }

    // MARK: Board

    /// Draws every connection (plus an optional pending thread) — shared by the live canvas and exports.
    /// `lastIsLoose` marks a final thread still being dragged, which has no knot at its free end yet.
    static func drawBoardStrings(
        _ entries: [(curve: YarnCurve, color: YarnColor, opacity: Double, highlighted: Bool)],
        in context: GraphicsContext,
        scale: CGFloat,
        lastIsLoose: Bool = false
    ) {
        drawShadows(entries.map { ($0.curve, $0.opacity) }, in: context, scale: scale)
        for (i, e) in entries.enumerated() {
            drawYarn(
                e.curve,
                color: e.color,
                in: context,
                scale: scale,
                opacity: e.opacity,
                highlighted: e.highlighted,
                seed: UInt64(i) &* 0x9E37_79B9 &+ UInt64(YarnColor.allCases.firstIndex(of: e.color) ?? 0),
                tails: !(lastIsLoose && i == entries.count - 1)
            )
        }
    }
}
