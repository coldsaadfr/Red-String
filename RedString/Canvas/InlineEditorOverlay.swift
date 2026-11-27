import SwiftUI

/// In-place text editing. The item straightens while editing and this overlay sits exactly on top of it
/// in screen space (AppKit text views don't survive SwiftUI rotation/scale effects), with fonts scaled to the zoom.
struct InlineEditorOverlay: View {
    let board: Board
    let controller: BoardController

    @FocusState private var focus: EditSession.Field?
    @Environment(\.boardFont) private var boardFont

    var body: some View {
        if let session = controller.editing, let item = board.item(session.itemID) {
            let zoom = controller.zoom
            let size = item.size
            let font = item.font ?? boardFont
            Group {
                if let paper = item.paper {
                    paperEditor(style: paper.style, font: font, zoom: zoom)
                } else {
                    captionEditor(font: font, zoom: zoom)
                }
            }
            .frame(width: size.width * zoom, height: size.height * zoom)
            .overlay {
                RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(Color.accentColor.opacity(0.85), lineWidth: 2)
                    .padding(-5)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .bottomTrailing) {
                Button("Done") { controller.endEditing() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .offset(y: 34)
            }
            .position(controller.toScreen(item.center))
            .task(id: session.itemID) {
                try? await Task.sleep(for: .milliseconds(40))
                focus = session.focus
            }
        }
    }

    private func paperEditor(style: PaperStyle, font: BoardFont, zoom: CGFloat) -> some View {
        let m = PaperMetrics.of(style, font: font)
        return VStack(alignment: .leading, spacing: m.titleSpacing * zoom) {
            TextField("Title", text: binding(\.title), axis: .vertical)
                .textFieldStyle(.plain)
                .font(m.titleFont(scale: zoom))
                .foregroundStyle(m.ink)
                .focused($focus, equals: .title)
                .onSubmit { focus = .body }
            TextEditor(text: binding(\.body))
                .font(m.bodyFont(scale: zoom))
                .lineSpacing(m.lineSpacing * zoom)
                .foregroundStyle(m.ink)
                .scrollContentBackground(.hidden)
                .scrollIndicators(.never)
                .focused($focus, equals: .body)
                .padding(.horizontal, -5)
        }
        .padding(EdgeInsets(
            top: m.insets.top * zoom,
            leading: m.insets.leading * zoom,
            bottom: m.insets.bottom * zoom,
            trailing: m.insets.trailing * zoom
        ))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func captionEditor(font: BoardFont, zoom: CGFloat) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            TextField("Caption", text: binding(\.caption))
                .textFieldStyle(.plain)
                .multilineTextAlignment(.center)
                .font(font.captionFont(scale: zoom))
                .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.2))
                .focused($focus, equals: .caption)
                .onSubmit { controller.endEditing() }
                .padding(.horizontal, 14 * zoom)
                .frame(height: PolaroidMetrics.captionHeight * zoom)
                .background(Color.white.opacity(0.35))
        }
    }

    private func binding(_ keyPath: WritableKeyPath<EditSession, String>) -> Binding<String> {
        let controller = controller
        return Binding(
            get: { controller.editing?[keyPath: keyPath] ?? "" },
            set: { controller.editing?[keyPath: keyPath] = $0 }
        )
    }
}
