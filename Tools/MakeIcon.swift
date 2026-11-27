// Renders the Red String app icon into RedString/Assets.xcassets/AppIcon.appiconset.
// Usage (from the project root): swift Tools/MakeIcon.swift
import AppKit

struct RNG: RandomNumberGenerator {
    var s: UInt64
    mutating func next() -> UInt64 {
        s &+= 0x9E3779B97F4A7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

func render(size px: Int) -> Data {
    let s = CGFloat(px)
    let k = s / 1024
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.translateBy(x: 0, y: s)
    ctx.scaleBy(x: 1, y: -1) // top-left origin
    var rng = RNG(s: 42)

    let outer = CGRect(x: 100 * k, y: 100 * k, width: 824 * k, height: 824 * k)
    let outerPath = CGPath(roundedRect: outer, cornerWidth: 185 * k, cornerHeight: 185 * k, transform: nil)

    // Drop shadow + wooden frame.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 18 * k), blur: 40 * k, color: CGColor(gray: 0, alpha: 0.45))
    ctx.addPath(outerPath)
    ctx.setFillColor(CGColor(srgbRed: 0.40, green: 0.24, blue: 0.12, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    let inner = outer.insetBy(dx: 46 * k, dy: 46 * k)
    let innerPath = CGPath(roundedRect: inner, cornerWidth: 140 * k, cornerHeight: 140 * k, transform: nil)
    ctx.saveGState()
    ctx.addPath(innerPath)
    ctx.clip()
    ctx.setFillColor(CGColor(srgbRed: 0.72, green: 0.53, blue: 0.34, alpha: 1))
    ctx.fill(inner)
    for _ in 0..<2600 {
        let t = CGFloat.random(in: 0...1, using: &rng)
        ctx.setFillColor(CGColor(srgbRed: 0.50 + t * 0.34, green: 0.33 + t * 0.34, blue: 0.18 + t * 0.3, alpha: .random(in: 0.4...0.85, using: &rng)))
        let r = CGFloat.random(in: 3...10, using: &rng) * k
        ctx.fillEllipse(in: CGRect(x: .random(in: inner.minX...inner.maxX, using: &rng), y: .random(in: inner.minY...inner.maxY, using: &rng), width: r * 2, height: r * 1.4))
    }
    // Vignette.
    let vignette = CGGradient(colorsSpace: space, colors: [CGColor(gray: 0, alpha: 0), CGColor(gray: 0, alpha: 0.45)] as CFArray, locations: [0.55, 1])!
    ctx.drawRadialGradient(vignette, startCenter: CGPoint(x: s / 2, y: s / 2), startRadius: 0, endCenter: CGPoint(x: s / 2, y: s / 2), endRadius: 470 * k, options: [])

    func card(center: CGPoint, size: CGSize, angle: CGFloat, fill: CGColor, draw: (CGContext, CGRect) -> Void) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: angle * .pi / 180)
        let rect = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        ctx.setShadow(offset: CGSize(width: 8 * k, height: 14 * k), blur: 22 * k, color: CGColor(gray: 0, alpha: 0.45))
        ctx.setFillColor(fill)
        ctx.fill(rect)
        ctx.setShadow(offset: .zero, blur: 0, color: nil)
        draw(ctx, rect)
        ctx.restoreGState()
    }

    // Polaroid.
    card(center: CGPoint(x: 360 * k, y: 430 * k), size: CGSize(width: 250 * k, height: 300 * k), angle: -7, fill: CGColor(srgbRed: 0.98, green: 0.97, blue: 0.95, alpha: 1)) { c, r in
        let photo = CGRect(x: r.minX + 18 * k, y: r.minY + 18 * k, width: r.width - 36 * k, height: r.width - 36 * k)
        let g = CGGradient(colorsSpace: space, colors: [CGColor(gray: 0.62, alpha: 1), CGColor(gray: 0.36, alpha: 1)] as CFArray, locations: [0, 1])!
        c.saveGState(); c.clip(to: photo)
        c.drawLinearGradient(g, start: CGPoint(x: photo.midX, y: photo.minY), end: CGPoint(x: photo.midX, y: photo.maxY), options: [])
        c.setFillColor(CGColor(gray: 0.85, alpha: 1))
        c.fillEllipse(in: CGRect(x: photo.midX - 38 * k, y: photo.minY + 42 * k, width: 76 * k, height: 84 * k))
        c.fillEllipse(in: CGRect(x: photo.midX - 85 * k, y: photo.minY + 138 * k, width: 170 * k, height: 160 * k))
        c.restoreGState()
    }

    // Index card with a stamp.
    card(center: CGPoint(x: 660 * k, y: 640 * k), size: CGSize(width: 300 * k, height: 190 * k), angle: 5, fill: CGColor(srgbRed: 0.99, green: 0.98, blue: 0.96, alpha: 1)) { c, r in
        c.setStrokeColor(CGColor(srgbRed: 0.9, green: 0.3, blue: 0.35, alpha: 1)); c.setLineWidth(3 * k)
        c.move(to: CGPoint(x: r.minX, y: r.minY + 46 * k)); c.addLine(to: CGPoint(x: r.maxX, y: r.minY + 46 * k)); c.strokePath()
        c.setStrokeColor(CGColor(srgbRed: 0.55, green: 0.7, blue: 0.92, alpha: 1)); c.setLineWidth(2 * k)
        var y = r.minY + 76 * k
        while y < r.maxY - 10 * k { c.move(to: CGPoint(x: r.minX, y: y)); c.addLine(to: CGPoint(x: r.maxX, y: y)); c.strokePath(); y += 28 * k }
        c.saveGState()
        c.translateBy(x: r.midX + 20 * k, y: r.midY + 20 * k); c.rotate(by: -0.25)
        c.setStrokeColor(CGColor(srgbRed: 0.78, green: 0.09, blue: 0.11, alpha: 0.9)); c.setLineWidth(8 * k)
        c.stroke(CGRect(x: -95 * k, y: -30 * k, width: 190 * k, height: 60 * k))
        c.restoreGState()
    }

    // Sticky note.
    card(center: CGPoint(x: 690 * k, y: 330 * k), size: CGSize(width: 190 * k, height: 190 * k), angle: 8, fill: CGColor(srgbRed: 1, green: 0.9, blue: 0.42, alpha: 1)) { _, _ in }

    // Red string with a catenary sag between three pins.
    let pins = [CGPoint(x: 360 * k, y: 300 * k), CGPoint(x: 690 * k, y: 255 * k), CGPoint(x: 650 * k, y: 565 * k)]
    func yarn(_ a: CGPoint, _ b: CGPoint, sag: CGFloat) {
        let path = CGMutablePath()
        path.move(to: a)
        path.addCurve(to: b, control1: CGPoint(x: a.x + (b.x - a.x) / 3, y: a.y + (b.y - a.y) / 3 + sag), control2: CGPoint(x: a.x + 2 * (b.x - a.x) / 3, y: a.y + 2 * (b.y - a.y) / 3 + sag))
        ctx.saveGState()
        ctx.translateBy(x: 10 * k, y: 18 * k)
        ctx.addPath(path); ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.35)); ctx.setLineWidth(14 * k); ctx.setLineCap(.round)
        ctx.setShadow(offset: .zero, blur: 10 * k, color: CGColor(gray: 0, alpha: 0.4))
        ctx.strokePath()
        ctx.restoreGState()
        ctx.addPath(path); ctx.setStrokeColor(CGColor(srgbRed: 0.45, green: 0.02, blue: 0.05, alpha: 1)); ctx.setLineWidth(17 * k); ctx.setLineCap(.round); ctx.strokePath()
        ctx.addPath(path); ctx.setStrokeColor(CGColor(srgbRed: 0.80, green: 0.08, blue: 0.12, alpha: 1)); ctx.setLineWidth(11 * k); ctx.strokePath()
    }
    yarn(pins[0], pins[1], sag: 170 * k)
    yarn(pins[1], pins[2], sag: 40 * k)
    yarn(pins[0], pins[2], sag: 190 * k)

    for p in pins {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 10 * k, height: 14 * k), blur: 12 * k, color: CGColor(gray: 0, alpha: 0.5))
        ctx.setFillColor(CGColor(srgbRed: 0.62, green: 0.05, blue: 0.08, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: p.x - 34 * k, y: p.y - 34 * k, width: 68 * k, height: 68 * k))
        ctx.restoreGState()
        ctx.setFillColor(CGColor(srgbRed: 0.88, green: 0.13, blue: 0.15, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: p.x - 29 * k, y: p.y - 31 * k, width: 56 * k, height: 56 * k))
        ctx.setFillColor(CGColor(gray: 1, alpha: 0.75))
        ctx.fillEllipse(in: CGRect(x: p.x - 18 * k, y: p.y - 22 * k, width: 18 * k, height: 12 * k))
    }
    ctx.restoreGState()

    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

let dir = URL(fileURLWithPath: "RedString/Assets.xcassets/AppIcon.appiconset", isDirectory: true)
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
var images: [[String: String]] = []
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(base)x\(base)\(scale == 2 ? "@2x" : "").png"
        try render(size: base * scale).write(to: dir.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(base)x\(base)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys]).write(to: dir.appendingPathComponent("Contents.json"))
let catalog: [String: Any] = ["info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: catalog, options: [.prettyPrinted]).write(to: dir.deletingLastPathComponent().appendingPathComponent("Contents.json"))
print("Wrote \(images.count) icon images to \(dir.path)")
