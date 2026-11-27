import SwiftUI

/// Root of each document window: board canvas, inspector and lightbox.
struct BoardWindowView: View {
    @ObservedObject var document: BoardDocument
    let fileURL: URL?
    var isEditable = true
    @State private var controller: BoardController
    @Environment(\.undoManager) private var undoManager
    @Environment(\.openWindow) private var openWindow

    init(document: BoardDocument, fileURL: URL?, isEditable: Bool = true) {
        self.document = document
        self.fileURL = fileURL
        self.isEditable = isEditable
        _controller = State(initialValue: BoardController(document: document))
    }

    var body: some View {
        @Bindable var controller = controller
        let board = document.board

        BoardCanvasView(board: board, controller: controller)
            .inspector(isPresented: $controller.showInspector) {
                InspectorView(board: board, controller: controller)
                    .inspectorColumnWidth(min: 270, ideal: 300, max: 400)
            }
            .overlay {
                if let imageID = controller.lightboxImageID {
                    LightboxView(
                        imageID: imageID,
                        caption: board.items.first { $0.photo?.imageID == imageID }?.caption ?? "",
                        controller: controller
                    )
                    .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.18), value: controller.lightboxImageID)
            .overlay(alignment: .bottom) {
                if !isEditable || controller.saveState == .locked {
                    LockedBoardBanner(controller: controller)
                        .padding(.bottom, 22)
                        .padding(.horizontal, 20)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(minWidth: 960, minHeight: 620)
            .environment(\.boardFont, board.defaultFont)
            .focusedSceneValue(\.boardController, controller)
            .onAppear {
                controller.undoManager = undoManager
                HomeWindow.register(openWindow)
                HomeWindow.boardWindowAppeared()
                if let fileURL { BoardLibrary.shared.record(fileURL) }
            }
            .onChange(of: fileURL) { _, url in
                // An untitled board was saved (or a board was moved): file it in the library.
                if let url { BoardLibrary.shared.record(url) }
            }
            .onChange(of: undoManager) { _, manager in controller.undoManager = manager }
            .onReceive(NotificationCenter.default.publisher(for: .NSUndoManagerDidCloseUndoGroup)) { _ in
                controller.undoRevision += 1
                controller.refreshSaveState()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { note in
                // File the board in the library as its window closes, while the app still has access to it.
                guard let window = note.object as? NSWindow, window === controller.window,
                      let url = controller.platformDocument?.fileURL else { return }
                BoardLibrary.shared.record(url)
            }
            .task {
                // Autosaves, Save As, renames and locks happen outside SwiftUI, so check the document regularly.
                while !Task.isCancelled {
                    controller.refreshSaveState()
                    try? await Task.sleep(for: .milliseconds(800))
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSUndoManagerDidUndoChange)) { _ in controller.undoRevision += 1 }
            .onReceive(NotificationCenter.default.publisher(for: .NSUndoManagerDidRedoChange)) { _ in controller.undoRevision += 1 }
            .onDisappear {
                controller.endEditing()
                HomeWindow.boardWindowDisappeared()
            }
    }
}
