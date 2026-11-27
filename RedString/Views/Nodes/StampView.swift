import SwiftUI

/// A distressed rubber-stamp impression.
struct StampView: View {
    let stamp: Stamp
    var maxWidth: CGFloat = 200

    var body: some View {
        let ink = Palette.ink(stamp.ink)
        Text(stamp.text)
            .font(.system(size: 30, weight: .black).width(.condensed))
            .kerning(1.6)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .foregroundStyle(ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(ink, lineWidth: 3))
            .padding(3)
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(ink, lineWidth: 1.2))
            .frame(maxWidth: maxWidth)
            .fixedSize(horizontal: false, vertical: true)
            .mask(
                Image(nsImage: Textures.distress)
                    .resizable(resizingMode: .tile)
            )
            .opacity(0.86)
            .blendMode(.multiply)
            .allowsHitTesting(false)
    }
}

/// A classic plastic pushpin seen from slightly above and to the left: a wide flange where it meets
/// the board, a ridged grip, and a glossy domed cap, with a cast shadow that stretches away from
/// the key light. Everything scales with `size` (the flange diameter).
struct PushpinView: View {
    let color: PinColor
    var highlighted = false
    var size: CGFloat = 16

    var body: some View {
        let s = size
        let base = Palette.pin(color)
        let shade = Palette.pinShade(color)
        let gleam = Palette.pinGleam(color)

        ZStack {
            // Cast shadow: a soft pool plus a darker contact core right under the flange.
            Ellipse()
                .fill(Color.black.opacity(0.32))
                .frame(width: s * 1.05, height: s * 0.8)
                .blur(radius: s * 0.14)
                .offset(x: s * 0.36, y: s * 0.46)
            Circle()
                .fill(Color.black.opacity(0.45))
                .frame(width: s * 0.9, height: s * 0.9)
                .blur(radius: s * 0.05)
                .offset(x: s * 0.08, y: s * 0.1)

            // Flange: the broad disc pressed against the board, lit on its upper-left rim.
            Circle()
                .fill(RadialGradient(
                    colors: [base, shade],
                    center: UnitPoint(x: 0.35, y: 0.3), startRadius: s * 0.1, endRadius: s * 0.62
                ))
                .overlay(
                    Circle().strokeBorder(
                        LinearGradient(colors: [gleam.opacity(0.9), .clear, Color.black.opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: max(s * 0.06, 0.6)
                    )
                )
                .frame(width: s, height: s)

            // Grip: a short ridged cylinder rising toward the viewer, so it shifts up-left.
            Circle()
                .fill(LinearGradient(colors: [shade, base, shade], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(
                    Circle()
                        .strokeBorder(
                            AngularGradient(
                                colors: [shade, gleam.opacity(0.6), shade, gleam.opacity(0.6), shade, gleam.opacity(0.6), shade],
                                center: .center
                            ),
                            lineWidth: max(s * 0.07, 0.6)
                        )
                )
                .frame(width: s * 0.68, height: s * 0.68)
                .shadow(color: .black.opacity(0.35), radius: s * 0.04, x: s * 0.03, y: s * 0.05)
                .offset(x: -s * 0.06, y: -s * 0.08)

            // Domed cap with a glossy specular highlight and a faint reflected rim light.
            Circle()
                .fill(RadialGradient(
                    colors: [gleam, base, shade],
                    center: UnitPoint(x: 0.34, y: 0.3), startRadius: 0, endRadius: s * 0.34
                ))
                .overlay(
                    Circle().strokeBorder(
                        LinearGradient(colors: [.clear, gleam.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: max(s * 0.04, 0.5)
                    )
                )
                .frame(width: s * 0.54, height: s * 0.54)
                .offset(x: -s * 0.1, y: -s * 0.13)
            Ellipse()
                .fill(Color.white.opacity(0.85))
                .frame(width: s * 0.2, height: s * 0.12)
                .rotationEffect(.degrees(-35))
                .blur(radius: s * 0.02)
                .offset(x: -s * 0.19, y: -s * 0.23)
            Circle()
                .fill(Color.white)
                .frame(width: s * 0.06, height: s * 0.06)
                .offset(x: -s * 0.24, y: -s * 0.25)
        }
        .frame(width: s, height: s)
        .background {
            if highlighted {
                Circle()
                    .fill(base.opacity(0.4))
                    .frame(width: s * 2.2, height: s * 2.2)
                    .blur(radius: s * 0.28)
                Circle()
                    .strokeBorder(Color.white.opacity(0.92), lineWidth: max(s * 0.09, 1.2))
                    .frame(width: s * 1.7, height: s * 1.7)
            }
        }
        .scaleEffect(highlighted ? 1.25 : 1)
    }
}

/// A manila tag hung from the middle of a thread.
struct HangingTagView: View {
    let text: String
    let seed: UInt64
    var selected = false

    @Environment(\.boardFont) private var boardFont

    var body: some View {
        let tilt = Double(Int(seed % 11) - 5)
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color(red: 0.3, green: 0.22, blue: 0.14))
                .frame(width: 1.2, height: 9)
            Text(text)
                .font(boardFont.tagFont())
                .foregroundStyle(Color(red: 0.16, green: 0.12, blue: 0.08))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .frame(maxWidth: 140)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
                .padding(.top, 12)
                .padding(.bottom, 6)
                .background(
                    TagShape()
                        .fill(LinearGradient(
                            colors: [Color(red: 0.93, green: 0.84, blue: 0.62), Color(red: 0.86, green: 0.75, blue: 0.52)],
                            startPoint: .top, endPoint: .bottom
                        ))
                )
                .overlay(TagShape().stroke(Color(red: 0.45, green: 0.33, blue: 0.18).opacity(selected ? 0.9 : 0.35), lineWidth: selected ? 1.6 : 0.8))
                .overlay(alignment: .top) {
                    Circle()
                        .fill(Color(red: 0.35, green: 0.25, blue: 0.12).opacity(0.55))
                        .frame(width: 5, height: 5)
                        .offset(y: 4)
                }
                .shadow(color: .black.opacity(0.3), radius: 2, x: 2, y: 3)
        }
        .rotationEffect(.degrees(tilt), anchor: .top)
    }
}

struct TagShape: Shape {
    func path(in rect: CGRect) -> Path {
        let cut: CGFloat = min(9, rect.width * 0.2)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + cut, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + cut))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + cut))
        p.closeSubpath()
        return p
    }
}
