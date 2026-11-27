import SwiftUI

extension FocusedValues {
    /// The controller of the frontmost board window.
    @Entry var boardController: BoardController?
}

struct BoardCommands: Commands {
    @FocusedValue(\.boardController) private var controller
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(before: .windowList) {
            Button("Case Files") { openWindow(id: HomeWindow.id) }
                .keyboardShortcut("1", modifiers: [.command, .shift])
            Divider()
        }

        CommandGroup(after: .newItem) {
            Button("Load Sample Mystery") { controller?.loadSampleMystery() }
                .disabled(controller == nil)
        }

        CommandGroup(after: .importExport) {
            Button("Import Photos…") { controller?.importPhotos() }
                .keyboardShortcut("i", modifiers: [.command, .shift])
                .disabled(controller == nil)
            Menu("Export Case File") {
                Button("Entire Board as PNG…") { controller?.export(.png, scope: .wholeBoard) }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                Button("Entire Board as PDF…") { controller?.export(.pdf, scope: .wholeBoard) }
                Divider()
                Button("Current View as PNG…") { controller?.export(.png, scope: .viewport) }
                Button("Current View as PDF…") { controller?.export(.pdf, scope: .viewport) }
            }
            .disabled(controller == nil)
        }

        CommandGroup(replacing: .textEditing) {
            Button("Evidence Spotlight…") { controller?.toggleSpotlight() }
                .keyboardShortcut("f", modifiers: .command)
                .disabled(controller == nil)
        }

        CommandMenu("Board") {
            Menu("Add Paper") {
                ForEach(PaperStyle.allCases) { style in
                    Button(style.displayName) { controller?.addPaper(style) }
                }
            }
            .disabled(controller == nil)
            Button("New Sticky Note") { controller?.addPaper(.sticky) }
                .keyboardShortcut("n", modifiers: [.command, .option])
                .disabled(controller == nil)
            Button(controller?.connectMode == true ? "Exit String-Connect Mode" : "String-Connect Mode") {
                controller?.connectMode.toggle()
            }
            .keyboardShortcut("k", modifiers: .command)
            .disabled(controller == nil)

            Menu("Default Font") {
                FontMenuItems(selection: controller?.board.defaultFont) { font in
                    controller?.setBoardFont(font ?? .default)
                }
            }
            .disabled(controller == nil)

            Divider()

            Button("Zoom In") { controller?.zoomIn() }
                .keyboardShortcut("=", modifiers: .command)
            Button("Zoom Out") { controller?.zoomOut() }
                .keyboardShortcut("-", modifiers: .command)
            Button("Actual Size") { controller?.actualSize() }
                .keyboardShortcut("1", modifiers: .command)
            Button("Zoom to Fit All Evidence") { controller?.zoomToFit() }
                .keyboardShortcut("0", modifiers: .command)

            Divider()

            Toggle("Show Mini-Map", isOn: Binding(
                get: { controller?.showMiniMap ?? false },
                set: { controller?.showMiniMap = $0 }
            ))
            .keyboardShortcut("m", modifiers: [.command, .shift])
            Toggle("Show Inspector", isOn: Binding(
                get: { controller?.showInspector ?? false },
                set: { controller?.showInspector = $0 }
            ))
            .keyboardShortcut("i", modifiers: [.command, .option])
            Picker("Theme", selection: Binding(
                get: { controller?.board.theme ?? .classicCork },
                set: { controller?.setTheme($0) }
            )) {
                ForEach(BoardTheme.allCases) { theme in
                    Text(theme.displayName).tag(theme)
                }
            }

            Divider()

            Button("Bring to Front") {
                if let c = controller { c.bringToFront(c.selection) }
            }
            .keyboardShortcut("]", modifiers: [.command, .shift])
            .disabled(controller?.selection.isEmpty ?? true)
            Button("Send to Back") {
                if let c = controller { c.sendToBack(c.selection) }
            }
            .keyboardShortcut("[", modifiers: [.command, .shift])
            .disabled(controller?.selection.isEmpty ?? true)
            Button("Delete Selection") { controller?.deleteSelection() }
                .disabled((controller?.selection.isEmpty ?? true) && controller?.selectedConnectionID == nil)
        }
    }
}
