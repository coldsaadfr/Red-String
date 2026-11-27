import SwiftUI
import UniformTypeIdentifiers

/// The pannable, zoomable corkboard. Layers, back to front:
/// cork → items → yarn (+ hit areas, tags) → pushpins → inline editor → lighting → chrome.
struct BoardCanvasView: View {
    static let space = "RedStringBoard"

    let board: Board
    let controller: BoardController

    @State private var dropTargeted = false

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let matches = controller.spotlightMatches(in: board)

            ZStack(alignment: .topLeading) {
                CorkBackgroundView(theme: board.theme, camera: controller.camera)
                    .contentShape(Rectangle())
                    .gesture(backgroundGesture)

                ZStack(alignment: .topLeading) {
                    ForEach(board.items) { item in
                        BoardItemView(
                            item: item,
                            image: controller.image(for: item),
                            controller: controller,
                            dimmed: matches.map { !$0.contains(item.id) } ?? false,
                            highlighted: matches?.contains(item.id) ?? false
                        )
                        .zIndex(controller.draggingIDs.contains(item.id) ? 1_000_000 + item.z : item.z)
                    }
                }
                .frame(width: size.width, height: size.height)

                StringLayer(board: board, controller: controller, matches: matches, size: size)
                PinLayer(board: board, controller: controller, matches: matches, size: size)
                InlineEditorOverlay(board: board, controller: controller)

                BoardLightingView(theme: board.theme)

                if dropTargeted {
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 4, dash: [14, 8]))
                        .padding(6)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: size.width, height: size.height)
            .coordinateSpace(.named(Self.space))
            .background(CanvasEventBridge(controller: controller))
            .onDrop(of: [.fileURL, .image], isTargeted: $dropTargeted) { providers, location in
                controller.handleDrop(providers, at: location)
            }
            .onAppear { controller.viewportDidChange(size) }
            .onChange(of: size) { _, newSize in controller.viewportDidChange(newSize) }
        }
        .clipped()
        .overlay(alignment: .top) {
            VStack(spacing: 10) {
                FloatingToolbar(board: board, controller: controller)
                if controller.spotlightActive {
                    SpotlightBar(board: board, controller: controller)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                if controller.connectMode {
                    ConnectModeBanner(controller: controller)
                        .transition(.opacity)
                }
            }
            .padding(.top, 12)
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: controller.spotlightActive)
            .animation(.easeInOut(duration: 0.2), value: controller.connectMode)
        }
        .overlay(alignment: .bottomTrailing) {
            if controller.showMiniMap, !board.items.isEmpty {
                MiniMapView(board: board, controller: controller)
                    .padding(16)
                    .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .bottomTrailing)))
            }
        }
        .overlay {
            if board.items.isEmpty {
                EmptyBoardView(controller: controller)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: controller.showMiniMap)
    }

    private var backgroundGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { value in
                controller.backgroundDragChanged(start: value.startLocation, translation: value.translation)
            }
            .onEnded { _ in
                controller.backgroundDragEnded()
            }
    }
}
