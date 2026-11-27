import SwiftUI

/// Full-resolution evidence viewer.
struct LightboxView: View {
    @Environment(\.boardFont) private var boardFont
    let imageID: String
    let caption: String
    let controller: BoardController

    @State private var actualSize = false
    @State private var image: NSImage?

    var body: some View {
        ZStack {
            Color.black.opacity(0.86)
                .ignoresSafeArea()
                .onTapGesture { close() }

            if let image {
                Group {
                    if actualSize {
                        ScrollView([.horizontal, .vertical]) {
                            Image(nsImage: image)
                                .resizable()
                                .interpolation(.high)
                                .frame(width: pointSize(of: image).width, height: pointSize(of: image).height)
                        }
                    } else {
                        Image(nsImage: image)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                            .padding(.horizontal, 60)
                            .padding(.top, 70)
                            .padding(.bottom, 60)
                            .shadow(color: .black.opacity(0.6), radius: 30, y: 10)
                    }
                }
                .transition(.opacity)
            } else {
                ProgressView().controlSize(.large)
            }

            VStack {
                HStack(spacing: 12) {
                    if !caption.isEmpty {
                        Text(caption)
                            .font(boardFont.captionFont(scale: 1.1))
                            .foregroundStyle(.white)
                    }
                    if let image, let rep = image.representations.first {
                        Text("\(rep.pixelsWide) × \(rep.pixelsHigh) px")
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    Spacer()
                    Picker("Zoom", selection: $actualSize) {
                        Text("Fit").tag(false)
                        Text("Actual Size").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    Button {
                        close()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 22))
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
                    .help("Close (Esc)")
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: Capsule())
                .environment(\.colorScheme, .dark)
                .padding(14)
                Spacer()
            }
        }
        .task(id: imageID) {
            let data = controller.document.imageData(imageID)
            image = data.flatMap(NSImage.init(data:))
        }
    }

    private func pointSize(of image: NSImage) -> CGSize {
        guard let rep = image.representations.first else { return image.size }
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        return CGSize(width: CGFloat(rep.pixelsWide) / scale, height: CGFloat(rep.pixelsHigh) / scale)
    }

    private func close() {
        withAnimation(.easeOut(duration: 0.18)) { controller.lightboxImageID = nil }
    }
}
