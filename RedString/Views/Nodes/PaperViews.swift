import AppKit
import SwiftUI

// MARK: - Fonts

extension EnvironmentValues {
    /// The board's default font, set at the root of each board window and export.
    @Entry var boardFont: BoardFont = .default
}

extension BoardFont {
    /// Relative size so different typefaces look about equally big at the same nominal size.
    var sizeFactor: CGFloat {
        switch self {
        case .helvetica, .rounded, .courier, .paperOriginals: 1
        case .serif: 1.04
        case .typewriter: 0.97
        case .handwriting: 1.14
        case .marker: 1.06
        }
    }

    /// The AppKit font, falling back to the system font if a face is missing.
    func nsFont(size: CGFloat, bold: Bool) -> NSFont {
        func named(_ name: String) -> NSFont? { NSFont(name: name, size: size) }
        func system(_ design: NSFontDescriptor.SystemDesign) -> NSFont {
            let base = NSFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular)
            return base.fontDescriptor.withDesign(design).flatMap { NSFont(descriptor: $0, size: size) } ?? base
        }
        let font: NSFont? = switch self {
        case .helvetica: named(bold ? "HelveticaNeue-Bold" : "HelveticaNeue") ?? named(bold ? "Helvetica-Bold" : "Helvetica")
        case .serif: system(.serif)
        case .typewriter: named(bold ? "AmericanTypewriter-Semibold" : "AmericanTypewriter")
        case .courier: named(bold ? "CourierNewPS-BoldMT" : "CourierNewPSMT")
        case .rounded: system(.rounded)
        case .handwriting: named("BradleyHandITCTT-Bold")
        case .marker: named(bold ? "MarkerFelt-Wide" : "MarkerFelt-Thin")
        case .paperOriginals: named(bold ? "HelveticaNeue-Bold" : "HelveticaNeue")
        }
        return font ?? .systemFont(ofSize: size, weight: bold ? .bold : .regular)
    }

    func font(size: CGFloat, bold: Bool = false) -> Font {
        Font(nsFont(size: size * sizeFactor, bold: bold) as CTFont)
    }

    /// Polaroid captions: Marker Felt for the original look, otherwise the chosen face.
    func captionFont(scale: CGFloat = 1) -> Font {
        self == .paperOriginals ? .custom("Marker Felt", size: 17 * scale) : font(size: 15 * scale, bold: self == .helvetica || self == .rounded)
    }

    /// Hanging tags on threads.
    func tagFont() -> Font {
        self == .paperOriginals ? .custom("Noteworthy", size: 12) : font(size: 11.5)
    }
}

/// Typography and layout for a paper style in a given font. Shared by the board rendering and the
/// inline editor, which scales the same metrics by the current zoom so edited text lines up with
/// the printed text.
struct PaperMetrics {
    let title: NSFont
    let body: NSFont
    let lineSpacing: CGFloat
    let titleSpacing: CGFloat
    let insets: EdgeInsets
    let ink: Color

    static func of(_ style: PaperStyle, font: BoardFont) -> PaperMetrics {
        let insets: EdgeInsets
        let ink: Color
        var titleSpacing: CGFloat
        switch style {
        case .typewriter:
            insets = EdgeInsets(top: 34, leading: 22, bottom: 18, trailing: 20)
            ink = Color(red: 0.15, green: 0.13, blue: 0.12)
            titleSpacing = 12
        case .legalPad:
            insets = EdgeInsets(top: 26, leading: 50, bottom: 12, trailing: 12)
            ink = Color(red: 0.12, green: 0.18, blue: 0.47)
            titleSpacing = 6
        case .indexCard:
            insets = EdgeInsets(top: 15, leading: 16, bottom: 10, trailing: 16)
            ink = Color(red: 0.11, green: 0.11, blue: 0.17)
            titleSpacing = 8
        case .sticky:
            insets = EdgeInsets(top: 30, leading: 16, bottom: 12, trailing: 14)
            ink = Color(red: 0.17, green: 0.15, blue: 0.11)
            titleSpacing = 4
        }

        let title: NSFont
        let body: NSFont
        var lineSpacing: CGFloat
        if font == .paperOriginals {
            // The original per-style faces.
            switch style {
            case .typewriter:
                title = NSFont(name: "CourierNewPS-BoldMT", size: 14) ?? .boldSystemFont(ofSize: 14)
                body = NSFont(name: "CourierNewPSMT", size: 12.5) ?? .systemFont(ofSize: 12.5)
                lineSpacing = 3
            case .legalPad:
                title = NSFont(name: "BradleyHandITCTT-Bold", size: 18) ?? .boldSystemFont(ofSize: 18)
                body = NSFont(name: "BradleyHandITCTT-Bold", size: 15) ?? .systemFont(ofSize: 15)
                lineSpacing = 3.2
            case .indexCard:
                title = NSFont(name: "MarkerFelt-Thin", size: 19) ?? .boldSystemFont(ofSize: 19)
                body = NSFont(name: "Noteworthy-Light", size: 13) ?? .systemFont(ofSize: 13)
                lineSpacing = 1
            case .sticky:
                title = NSFont(name: "MarkerFelt-Thin", size: 18) ?? .boldSystemFont(ofSize: 18)
                body = NSFont(name: "Noteworthy-Light", size: 14) ?? .systemFont(ofSize: 14)
                lineSpacing = 0
            }
        } else {
            let (titleSize, bodySize): (CGFloat, CGFloat) = switch style {
            case .typewriter: (15, 12.5)
            case .legalPad: (16, 13.5)
            case .indexCard: (17, 12.5)
            case .sticky: (17, 14)
            }
            title = font.nsFont(size: titleSize * font.sizeFactor, bold: true)
            body = font.nsFont(size: bodySize * font.sizeFactor, bold: false)
            lineSpacing = style == .sticky ? 1 : 3
        }

        switch style {
        case .legalPad:
            // Sit every line of the body on the pad's ruled lines.
            lineSpacing = max(LegalPadSheet.ruleSpacing - lineHeight(body), 0)
            titleSpacing = max(titleSpacing, 4)
        case .indexCard:
            // Title above the red rule; body lines resting on the blue rules below it.
            lineSpacing = max(IndexCardSheet.ruleSpacing - lineHeight(body), 0)
            let bodyTop = IndexCardSheet.firstRule - ceil(body.ascender) - 2
            titleSpacing = max(bodyTop - insets.top - lineHeight(title), 4)
        default:
            break
        }
        return PaperMetrics(title: title, body: body, lineSpacing: lineSpacing, titleSpacing: titleSpacing, insets: insets, ink: ink)
    }

    static func lineHeight(_ font: NSFont) -> CGFloat {
        ceil(font.ascender) + ceil(-font.descender) + font.leading
    }

    func titleFont(scale: CGFloat = 1) -> Font { Self.scaled(title, scale) }
    func bodyFont(scale: CGFloat = 1) -> Font { Self.scaled(body, scale) }

    private static func scaled(_ font: NSFont, _ scale: CGFloat) -> Font {
        let sized = scale == 1 ? font : (NSFont(descriptor: font.fontDescriptor, size: font.pointSize * scale) ?? font)
        return Font(sized as CTFont)
    }
}

struct PaperView: View {
    let paper: PaperContent
    let seed: UInt64
    var font: BoardFont = .default
    var hideText = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            PaperBackground(style: paper.style, stickyColor: paper.stickyColor, seed: seed)
            if !hideText {
                PaperText(paper: paper, font: font)
            }
        }
    }
}

struct PaperText: View {
    let paper: PaperContent
    let font: BoardFont

    var body: some View {
        let m = PaperMetrics.of(paper.style, font: font)
        VStack(alignment: .leading, spacing: m.titleSpacing) {
            if !paper.title.isEmpty {
                Text(paper.title)
                    .font(m.titleFont())
                    .foregroundStyle(m.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !paper.body.isEmpty {
                Text(paper.body)
                    .font(m.bodyFont())
                    .lineSpacing(m.lineSpacing)
                    .foregroundStyle(m.ink.opacity(0.9))
            }
        }
        .padding(m.insets)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipped()
    }
}

// MARK: - Backgrounds

struct PaperBackground: View {
    let style: PaperStyle
    let stickyColor: StickyColor
    let seed: UInt64

    var body: some View {
        switch style {
        case .typewriter: TypewriterSheet(seed: seed)
        case .legalPad: LegalPadSheet()
        case .indexCard: IndexCardSheet()
        case .sticky: StickyNoteSheet(color: stickyColor, seed: seed)
        }
    }
}

private struct GrainOverlay: View {
    var opacity: Double

    var body: some View {
        Image(nsImage: Textures.paperGrain)
            .resizable(resizingMode: .tile)
            .opacity(opacity)
            .blendMode(.multiply)
            .allowsHitTesting(false)
    }
}

struct TypewriterSheet: View {
    let seed: UInt64

    var body: some View {
        var rng = SplitMix64(seed: seed)
        let hasRing = rng.next() % 3 == 0
        let ringX = CGFloat.random(in: 0.55...0.85, using: &rng)
        let ringY = CGFloat.random(in: 0.6...0.85, using: &rng)
        let creaseY = CGFloat.random(in: 0.3...0.38, using: &rng)

        return GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(LinearGradient(
                        colors: [Color(red: 0.965, green: 0.94, blue: 0.86), Color(red: 0.93, green: 0.885, blue: 0.77)],
                        startPoint: .top, endPoint: .bottom
                    ))
                // Aged, foxed edges.
                Rectangle()
                    .fill(RadialGradient(
                        colors: [.clear, Color(red: 0.55, green: 0.40, blue: 0.18).opacity(0.24)],
                        center: .center,
                        startRadius: min(geo.size.width, geo.size.height) * 0.42,
                        endRadius: max(geo.size.width, geo.size.height) * 0.78
                    ))
                GrainOverlay(opacity: 0.75)
                // Fold crease.
                VStack(spacing: 0) {
                    Rectangle().fill(Color.white.opacity(0.45)).frame(height: 0.8)
                    Rectangle().fill(Color.black.opacity(0.07)).frame(height: 1.2)
                }
                .offset(y: geo.size.height * creaseY)
                if hasRing {
                    Circle()
                        .stroke(Color(red: 0.50, green: 0.30, blue: 0.12).opacity(0.13), lineWidth: 5)
                        .frame(width: 78, height: 78)
                        .blur(radius: 0.8)
                        .position(x: geo.size.width * ringX, y: geo.size.height * ringY)
                }
            }
        }
    }
}

struct LegalPadSheet: View {
    static let firstRule: CGFloat = 58
    nonisolated static let ruleSpacing: CGFloat = 21.5

    var body: some View {
        ZStack {
            Rectangle().fill(Color(red: 0.995, green: 0.94, blue: 0.58))
            Canvas { ctx, size in
                var y = Self.firstRule
                var rules = Path()
                while y < size.height - 4 {
                    rules.move(to: CGPoint(x: 0, y: y))
                    rules.addLine(to: CGPoint(x: size.width, y: y))
                    y += Self.ruleSpacing
                }
                ctx.stroke(rules, with: .color(Color(red: 0.42, green: 0.58, blue: 0.82).opacity(0.55)), lineWidth: 0.8)

                var margin = Path()
                for x in [40.0, 43.5] {
                    margin.move(to: CGPoint(x: x, y: 0))
                    margin.addLine(to: CGPoint(x: x, y: size.height))
                }
                ctx.stroke(margin, with: .color(Color(red: 0.86, green: 0.25, blue: 0.25).opacity(0.7)), lineWidth: 0.9)

                // Perforated top edge where it was torn from the pad.
                var x: CGFloat = 4
                while x < size.width {
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: 3, width: 2.4, height: 2.4)), with: .color(Color.black.opacity(0.12)))
                    x += 7
                }
            }
            LinearGradient(colors: [.clear, Color.black.opacity(0.05)], startPoint: .top, endPoint: .bottom)
            GrainOverlay(opacity: 0.5)
        }
    }
}

struct IndexCardSheet: View {
    nonisolated static let redRule: CGFloat = 46
    nonisolated static let firstRule: CGFloat = 66
    nonisolated static let ruleSpacing: CGFloat = 19.5

    var body: some View {
        ZStack {
            Rectangle().fill(Color(red: 0.995, green: 0.99, blue: 0.975))
            Canvas { ctx, size in
                var red = Path()
                red.move(to: CGPoint(x: 0, y: Self.redRule))
                red.addLine(to: CGPoint(x: size.width, y: Self.redRule))
                ctx.stroke(red, with: .color(Color(red: 0.90, green: 0.30, blue: 0.35)), lineWidth: 1.3)

                var blue = Path()
                var y = Self.firstRule
                while y < size.height - 6 {
                    blue.move(to: CGPoint(x: 0, y: y))
                    blue.addLine(to: CGPoint(x: size.width, y: y))
                    y += Self.ruleSpacing
                }
                ctx.stroke(blue, with: .color(Color(red: 0.52, green: 0.70, blue: 0.92).opacity(0.75)), lineWidth: 0.7)
            }
            GrainOverlay(opacity: 0.25)
        }
    }
}

struct StickyNoteSheet: View {
    let color: StickyColor
    let seed: UInt64

    var body: some View {
        let curlRight = seed % 2 == 0
        ZStack {
            Rectangle().fill(Palette.sticky(color))
            LinearGradient(
                colors: [Color.white.opacity(0.22), .clear, .clear, Color.black.opacity(0.08)],
                startPoint: .top, endPoint: .bottom
            )
            // The adhesive strip along the top is slightly glossier.
            VStack {
                Rectangle().fill(Color.white.opacity(0.12)).frame(height: 26)
                Spacer()
            }
            RadialGradient(
                colors: [Color.black.opacity(0.12), .clear],
                center: curlRight ? .bottomTrailing : .bottomLeading,
                startRadius: 0, endRadius: 70
            )
            GrainOverlay(opacity: 0.3)
        }
        .background(alignment: .bottom) {
            // Curl shadow: the lower edge lifts off the board, so the shadow grows toward the corners.
            CurlShadowShape()
                .fill(Color.black.opacity(0.32))
                .frame(height: 16)
                .blur(radius: 4)
                .offset(y: 6)
                .padding(.horizontal, 4)
        }
    }
}

struct CurlShadowShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.minY + 2))
        p.closeSubpath()
        return p
    }
}
