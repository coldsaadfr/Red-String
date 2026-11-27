import SwiftUI

struct PhotoView: View {
    let photo: PhotoContent
    let image: NSImage?
    let seed: UInt64
    var font: BoardFont = .default
    var hideCaption = false

    var body: some View {
        switch photo.frame {
        case .polaroid:
            PolaroidView(photo: photo, image: image, seed: seed, font: font, hideCaption: hideCaption)
        case .glossy:
            GlossyPrintView(photo: photo, image: image, seed: seed)
        }
    }
}

/// The photographic emulsion: the imported image or a silhouette placeholder.
/// It always takes exactly the size it is offered and crops the image to it, so a wide or tall
/// photo can never spill over a frame's border.
struct PhotoSurface: View {
    let image: NSImage?
    let seed: UInt64
    var vintage = false

    var body: some View {
        Color.clear
            .overlay {
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fill)
                } else {
                    PlaceholderPortrait(seed: seed)
                }
            }
            .overlay {
                if vintage {
                    Rectangle()
                        .fill(Color(red: 1, green: 0.88, blue: 0.68).opacity(0.14))
                        .blendMode(.multiply)
                    GeometryReader { geo in
                        RadialGradient(
                            colors: [.clear, Color.black.opacity(0.24)],
                            center: .center,
                            startRadius: geo.size.width * 0.28,
                            endRadius: geo.size.width * 0.78
                        )
                    }
                }
            }
            .clipped()
    }
}

struct PlaceholderPortrait: View {
    let seed: UInt64

    var body: some View {
        let tone = 0.42 + Double(seed % 7) * 0.025
        GeometryReader { geo in
            ZStack {
                LinearGradient(
                    colors: [Color(white: tone + 0.18), Color(white: tone - 0.08)],
                    startPoint: .top, endPoint: .bottom
                )
                Image(systemName: "person.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(
                        LinearGradient(colors: [Color(white: 0.86), Color(white: 0.70)], startPoint: .top, endPoint: .bottom)
                    )
                    .frame(width: geo.size.width * 0.66)
                    .offset(y: geo.size.height * 0.2)
                    .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                Image(nsImage: Textures.paperGrain)
                    .resizable(resizingMode: .tile)
                    .opacity(0.6)
                    .blendMode(.multiply)
            }
        }
    }
}

struct PolaroidView: View {
    let photo: PhotoContent
    let image: NSImage?
    let seed: UInt64
    var font: BoardFont = .default
    var hideCaption = false

    var body: some View {
        let m = PolaroidMetrics.self
        ZStack(alignment: .topLeading) {
            // The card stock.
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.99, green: 0.985, blue: 0.97), Color(red: 0.925, green: 0.92, blue: 0.895)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                Image(nsImage: Textures.paperGrain)
                    .resizable(resizingMode: .tile)
                    .opacity(0.3)
                    .blendMode(.multiply)
            }

            // The photo window, recessed slightly into the frame.
            PhotoSurface(image: image, seed: seed, vintage: true)
                .frame(width: m.photoSide, height: m.photoSide)
                .overlay(
                    Rectangle()
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.black.opacity(0.32), Color.black.opacity(0.08)],
                                startPoint: .topLeading, endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.2
                        )
                )
                .overlay(alignment: .top) {
                    LinearGradient(colors: [Color.black.opacity(0.18), .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 5)
                }
                .offset(x: m.sideBorder, y: m.topBorder)

            // The caption, written in the chin below the photo and never overlapping it.
            Group {
                if !hideCaption, !photo.caption.isEmpty {
                    Text(photo.caption)
                        .font(font.captionFont())
                        .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.2))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, m.sideBorder + 4)
                        .padding(.vertical, 5)
                        .rotationEffect(.degrees(Double(seed % 5) - 2))
                }
            }
            .frame(width: m.width, height: m.captionHeight)
            .offset(y: m.topBorder + m.photoSide)
        }
        .frame(width: m.width, height: m.height, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: 1.5))
        .overlay(RoundedRectangle(cornerRadius: 1.5).strokeBorder(Color.black.opacity(0.08), lineWidth: 0.6))
    }
}

struct GlossyPrintView: View {
    let photo: PhotoContent
    let image: NSImage?
    let seed: UInt64

    var body: some View {
        ZStack {
            PhotoSurface(image: image, seed: seed)
            // Glossy sheen.
            LinearGradient(
                stops: [
                    .init(color: .white.opacity(0.30), location: 0),
                    .init(color: .white.opacity(0.06), location: 0.35),
                    .init(color: .clear, location: 0.55),
                    .init(color: .white.opacity(0.08), location: 1),
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .blendMode(.screen)
            RoundedRectangle(cornerRadius: 2)
                .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.7)
        }
        .clipShape(RoundedRectangle(cornerRadius: 2))
        .overlay(alignment: .topLeading) {
            if photo.mount == .tape {
                TapeStrip(seed: seed)
                    .rotationEffect(.degrees(-38))
                    .offset(x: -24, y: -4)
            }
        }
        .overlay(alignment: .topTrailing) {
            if photo.mount == .tape {
                TapeStrip(seed: seed &+ 1)
                    .rotationEffect(.degrees(36))
                    .offset(x: 24, y: -4)
            }
        }
    }
}

/// Translucent masking tape with torn, zig-zag ends.
struct TapeStrip: View {
    let seed: UInt64

    var body: some View {
        TornTapeShape(seed: seed)
            .fill(Color(red: 0.95, green: 0.91, blue: 0.78).opacity(0.62))
            .overlay(
                TornTapeShape(seed: seed)
                    .fill(LinearGradient(colors: [Color.white.opacity(0.25), .clear, Color.black.opacity(0.05)], startPoint: .top, endPoint: .bottom))
            )
            .frame(width: 84, height: 26)
            .shadow(color: .black.opacity(0.12), radius: 1, x: 0.5, y: 1)
    }
}

struct TornTapeShape: Shape {
    let seed: UInt64

    func path(in rect: CGRect) -> Path {
        var rng = SplitMix64(seed: seed)
        var p = Path()
        let teeth = 6
        let step = rect.height / CGFloat(teeth)
        p.move(to: CGPoint(x: rect.minX + 3, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - 3, y: rect.minY))
        for i in 1...teeth {
            let jitter = CGFloat.random(in: 0...4, using: &rng)
            p.addLine(to: CGPoint(x: rect.maxX - (i.isMultiple(of: 2) ? 3 : 0) - jitter * 0.4, y: rect.minY + step * CGFloat(i)))
        }
        p.addLine(to: CGPoint(x: rect.minX + 3, y: rect.maxY))
        for i in stride(from: teeth - 1, through: 0, by: -1) {
            let jitter = CGFloat.random(in: 0...4, using: &rng)
            p.addLine(to: CGPoint(x: rect.minX + (i.isMultiple(of: 2) ? 3 : 0) + jitter * 0.4, y: rect.minY + step * CGFloat(i)))
        }
        p.closeSubpath()
        return p
    }
}
