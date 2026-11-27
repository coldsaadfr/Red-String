import Foundation
import CoreGraphics
import SwiftUI

// MARK: - Item geometry

extension BoardItem {
    /// Distance from the item's top edge to its connection pushpin.
    static let pinInset: CGFloat = 14

    /// Natural (unscaled, unrotated) size in board points.
    var size: CGSize {
        switch content {
        case .paper(let p):
            switch p.style {
            case .typewriter: CGSize(width: 250, height: 320)
            case .legalPad: CGSize(width: 240, height: 300)
            case .indexCard: CGSize(width: 300, height: 180)
            case .sticky: CGSize(width: 180, height: 180)
            }
        case .photo(let p):
            switch p.frame {
            case .polaroid:
                CGSize(width: PolaroidMetrics.width, height: PolaroidMetrics.height)
            case .glossy:
                Self.glossySize(aspect: p.aspect)
            }
        }
    }

    static func glossySize(aspect: Double) -> CGSize {
        let a = aspect > 0.05 ? aspect : 1.35
        let width: CGFloat = a >= 1 ? 270 : 210
        let height = min(max(width / a, 150), 340)
        return CGSize(width: width, height: height)
    }

    /// The pin's offset from the item center before rotation.
    var pinOffset: CGPoint {
        CGPoint(x: 0, y: -size.height / 2 + Self.pinInset)
    }

    /// Pin location in board coordinates for a given pose.
    func pinPoint(center c: CGPoint? = nil, rotation r: Double? = nil, scale: CGFloat = 1) -> CGPoint {
        let origin = c ?? center
        let angle = (r ?? rotation) * .pi / 180
        let o = pinOffset
        let x = (o.x * cos(angle) - o.y * sin(angle)) * scale
        let y = (o.x * sin(angle) + o.y * cos(angle)) * scale
        return CGPoint(x: origin.x + x, y: origin.y + y)
    }

    /// Axis-aligned bounds of the rotated item in board coordinates.
    func boundingRect(center c: CGPoint? = nil, rotation r: Double? = nil) -> CGRect {
        let origin = c ?? center
        let angle = (r ?? rotation) * .pi / 180
        let s = size
        let w = abs(s.width * cos(angle)) + abs(s.height * sin(angle))
        let h = abs(s.width * sin(angle)) + abs(s.height * cos(angle))
        return CGRect(x: origin.x - w / 2, y: origin.y - h / 2, width: w, height: h)
    }

    /// Converts a board point into the item's unrotated local space (origin top-left).
    func localPoint(of p: CGPoint) -> CGPoint {
        let angle = -rotation * .pi / 180
        let dx = p.x - center.x
        let dy = p.y - center.y
        let x = dx * cos(angle) - dy * sin(angle)
        let y = dx * sin(angle) + dy * cos(angle)
        return CGPoint(x: x + size.width / 2, y: y + size.height / 2)
    }

    func contains(_ p: CGPoint) -> Bool {
        let l = localPoint(of: p)
        return l.x >= 0 && l.y >= 0 && l.x <= size.width && l.y <= size.height
    }
}

/// Proportions of an instant-film print: equal narrow borders on three sides and a deep "chin" for the caption.
enum PolaroidMetrics {
    static let width: CGFloat = 220
    static let height: CGFloat = 266
    /// Left and right border.
    static let sideBorder: CGFloat = 11
    static let topBorder: CGFloat = 13
    static var photoSide: CGFloat { width - sideBorder * 2 }
    static var photoRect: CGRect { CGRect(x: sideBorder, y: topBorder, width: photoSide, height: photoSide) }
    static var captionHeight: CGFloat { height - topBorder - photoSide }
}

extension Board {
    var contentBounds: CGRect? {
        guard let first = items.first else { return nil }
        return items.dropFirst().reduce(first.boundingRect()) { $0.union($1.boundingRect()) }
    }
}

// MARK: - Camera

struct Camera: Equatable, Sendable {
    var zoom: CGFloat
    var pan: CGPoint

    static let minZoom: CGFloat = 0.25
    static let maxZoom: CGFloat = 2.5

    func toScreen(_ p: CGPoint) -> CGPoint {
        CGPoint(x: p.x * zoom + pan.x, y: p.y * zoom + pan.y)
    }

    func toBoard(_ p: CGPoint) -> CGPoint {
        CGPoint(x: (p.x - pan.x) / zoom, y: (p.y - pan.y) / zoom)
    }

    var transform: CGAffineTransform {
        CGAffineTransform(a: zoom, b: 0, c: 0, d: zoom, tx: pan.x, ty: pan.y)
    }

    func visibleBoardRect(in size: CGSize) -> CGRect {
        let o = toBoard(.zero)
        return CGRect(x: o.x, y: o.y, width: size.width / zoom, height: size.height / zoom)
    }

    static func clampZoom(_ z: CGFloat) -> CGFloat {
        min(max(z, minZoom), maxZoom)
    }
}

// MARK: - Yarn curve (catenary approximation)

/// A cubic Bézier that approximates a hanging thread. Both control points are pulled down
/// by the same amount, which reproduces the catenary's droop and its lean toward the lower pin.
struct YarnCurve: Equatable, Sendable {
    var start: CGPoint
    var c1: CGPoint
    var c2: CGPoint
    var end: CGPoint

    init(start: CGPoint, c1: CGPoint, c2: CGPoint, end: CGPoint) {
        self.start = start
        self.c1 = c1
        self.c2 = c2
        self.end = end
    }

    /// Builds a sagging thread between two pins in board space.
    init(hanging a: CGPoint, to b: CGPoint, slack: CGFloat = 1) {
        let d = hypot(b.x - a.x, b.y - a.y)
        // Sag grows with span, but horizontal spans sag more than near-vertical ones.
        let horizontalness = d > 0.001 ? abs(b.x - a.x) / d : 0
        let sag = min(10 + d * (0.07 + 0.09 * horizontalness), 170) * slack
        let k = sag / 0.75 // cubic midpoint droop = 0.75 * control offset
        start = a
        end = b
        c1 = CGPoint(x: a.x + (b.x - a.x) / 3, y: a.y + (b.y - a.y) / 3 + k)
        c2 = CGPoint(x: a.x + 2 * (b.x - a.x) / 3, y: a.y + 2 * (b.y - a.y) / 3 + k)
    }

    func point(at t: CGFloat) -> CGPoint {
        let mt = 1 - t
        let a = mt * mt * mt
        let b = 3 * mt * mt * t
        let c = 3 * mt * t * t
        let d = t * t * t
        return CGPoint(
            x: a * start.x + b * c1.x + c * c2.x + d * end.x,
            y: a * start.y + b * c1.y + c * c2.y + d * end.y
        )
    }

    func tangent(at t: CGFloat) -> CGVector {
        let mt = 1 - t
        let x = 3 * mt * mt * (c1.x - start.x) + 6 * mt * t * (c2.x - c1.x) + 3 * t * t * (end.x - c2.x)
        let y = 3 * mt * mt * (c1.y - start.y) + 6 * mt * t * (c2.y - c1.y) + 3 * t * t * (end.y - c2.y)
        return CGVector(dx: x, dy: y)
    }

    var midpoint: CGPoint { point(at: 0.5) }

    var path: Path {
        var p = Path()
        p.move(to: start)
        p.addCurve(to: end, control1: c1, control2: c2)
        return p
    }

    func applying(_ t: CGAffineTransform) -> YarnCurve {
        YarnCurve(start: start.applying(t), c1: c1.applying(t), c2: c2.applying(t), end: end.applying(t))
    }

    func offsetBy(dx: CGFloat, dy: CGFloat) -> YarnCurve {
        applying(CGAffineTransform(translationX: dx, y: dy))
    }

    /// Approximate arc length.
    var length: CGFloat {
        var total: CGFloat = 0
        var prev = start
        for i in 1...24 {
            let p = point(at: CGFloat(i) / 24)
            total += hypot(p.x - prev.x, p.y - prev.y)
            prev = p
        }
        return total
    }

    func nearestT(to target: CGPoint) -> CGFloat {
        var best: CGFloat = 0.5
        var bestD = CGFloat.greatestFiniteMagnitude
        for i in 0...60 {
            let t = CGFloat(i) / 60
            let p = point(at: t)
            let d = hypot(p.x - target.x, p.y - target.y)
            if d < bestD { bestD = d; best = t }
        }
        return best
    }

    func distance(to target: CGPoint) -> CGFloat {
        let p = point(at: nearestT(to: target))
        return hypot(p.x - target.x, p.y - target.y)
    }

    /// de Casteljau split.
    func split(at t: CGFloat) -> (YarnCurve, YarnCurve) {
        func lerp(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
            CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
        }
        let p01 = lerp(start, c1)
        let p12 = lerp(c1, c2)
        let p23 = lerp(c2, end)
        let p012 = lerp(p01, p12)
        let p123 = lerp(p12, p23)
        let mid = lerp(p012, p123)
        return (
            YarnCurve(start: start, c1: p01, c2: p012, end: mid),
            YarnCurve(start: mid, c1: p123, c2: p23, end: end)
        )
    }
}

// MARK: - Deterministic randomness

/// Small, fast, seedable generator so textures and per-item flourishes stay stable between launches.
struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

extension UUID {
    /// Stable 64-bit seed derived from the UUID bytes.
    var seed: UInt64 {
        let u = uuid
        let bytes = [u.0, u.1, u.2, u.3, u.4, u.5, u.6, u.7]
        return bytes.reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
    }
}

extension CGPoint {
    static func + (l: CGPoint, r: CGPoint) -> CGPoint { CGPoint(x: l.x + r.x, y: l.y + r.y) }
    static func - (l: CGPoint, r: CGPoint) -> CGPoint { CGPoint(x: l.x - r.x, y: l.y - r.y) }
    func distance(to p: CGPoint) -> CGFloat { hypot(p.x - x, p.y - y) }
}
