import SwiftUI

/// Right-hand inspector. Shows the selected thread, the selected item(s), or case-level settings.
struct InspectorView: View {
    let board: Board
    let controller: BoardController

    var body: some View {
        Form {
            if let connectionID = controller.selectedConnectionID, let connection = board.connection(connectionID) {
                ConnectionInspector(board: board, connection: connection, controller: controller)
            } else if controller.selection.count == 1, let id = controller.selection.first, let item = board.item(id) {
                ItemInspector(item: item, controller: controller)
            } else if controller.selection.count > 1 {
                MultiSelectionInspector(board: board, controller: controller)
            } else {
                BoardInspector(board: board, controller: controller)
            }
        }
        .formStyle(.grouped)
    }
}

struct BoardInspector: View {
    let board: Board
    let controller: BoardController

    var body: some View {
        Section("Case") {
            TextField("Title", text: Binding(
                get: { board.title },
                set: { value in controller.mutate("Rename Case", coalesceKey: "case-title") { $0.title = value } }
            ))
            Picker("Board", selection: Binding(get: { board.theme }, set: { controller.setTheme($0) })) {
                ForEach(BoardTheme.allCases) { theme in
                    Text(theme.displayName).tag(theme)
                }
            }
            FontPicker(label: "Default Font", selection: board.defaultFont) { font in
                controller.setBoardFont(font ?? .default)
            }
            LabeledContent("Evidence", value: "\(board.items.count)")
            LabeledContent("Threads", value: "\(board.connections.count)")
        }

        Section("Add Evidence") {
            ForEach(PaperStyle.allCases) { style in
                Button {
                    controller.addPaper(style)
                } label: {
                    Label(style.displayName, systemImage: style.symbolName)
                }
            }
            Button {
                controller.importPhotos()
            } label: {
                Label("Import Photos…", systemImage: "photo.on.rectangle.angled")
            }
            Button {
                controller.loadSampleMystery()
            } label: {
                Label("Load Sample Mystery", systemImage: "magnifyingglass.circle")
            }
        }

        Section("Thread Colors") {
            ForEach(YarnColor.allCases) { color in
                HStack {
                    Capsule().fill(Palette.yarn(color)).frame(width: 26, height: 5)
                    Text(color.displayName)
                    Spacer()
                    Text(color.meaning).foregroundStyle(.secondary)
                }
            }
        }

        Section("Handy Moves") {
            ShortcutRow(keys: "Double-click", action: "Edit note · open photo")
            ShortcutRow(keys: "Drag a pin", action: "Tie a thread")
            ShortcutRow(keys: "⌥-click thread", action: "Snip it")
            ShortcutRow(keys: "Space-drag", action: "Pan the board")
            ShortcutRow(keys: "Pinch · ⌘-scroll", action: "Zoom")
            ShortcutRow(keys: "⌘0", action: "Zoom to fit")
            ShortcutRow(keys: "⌘F", action: "Evidence Spotlight")
            ShortcutRow(keys: "⌘V", action: "Paste photo or text")
        }
    }
}

private struct ShortcutRow: View {
    let keys: String
    let action: String

    var body: some View {
        LabeledContent {
            Text(action).foregroundStyle(.secondary)
        } label: {
            Text(keys).font(.system(.body, design: .rounded).weight(.medium))
        }
    }
}

struct MultiSelectionInspector: View {
    let board: Board
    let controller: BoardController

    var body: some View {
        let ids = controller.selection
        Section("\(ids.count) Items Selected") {
            Button("Straighten All") { controller.straighten(ids) }
            Button("Bring to Front") { controller.bringToFront(ids) }
            Button("Send to Back") { controller.sendToBack(ids) }
            if ids.count == 2 {
                let pair = Array(ids)
                Button("Tie Thread Between Them") { controller.connect(pair[0], pair[1]) }
                    .disabled(board.hasConnection(between: pair[0], and: pair[1]))
            }
        }
        Section("Font") {
            let fonts = Set(ids.map { board.item($0)?.font })
            FontPicker(label: "Font", selection: fonts.count == 1 ? fonts.first ?? nil : nil, boardDefault: board.defaultFont) { font in
                controller.setFont(font, for: ids)
            }
        }
        StampTool(ids: ids, hasStamp: ids.contains { board.item($0)?.stamp != nil }, controller: controller)
        Section {
            Button("Delete \(ids.count) Items", role: .destructive) { controller.deleteSelection() }
        }
    }
}
