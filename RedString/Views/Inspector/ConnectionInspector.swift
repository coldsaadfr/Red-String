import SwiftUI

struct ConnectionInspector: View {
    let board: Board
    let connection: Connection
    let controller: BoardController

    static func label(for item: BoardItem) -> String {
        switch item.content {
        case .paper(let p):
            let firstLine = p.title.split(separator: "\n").last.map(String.init) ?? ""
            return firstLine.isEmpty ? p.style.displayName : firstLine
        case .photo(let p):
            return p.caption.isEmpty ? "Photo" : p.caption
        }
    }

    var body: some View {
        let id = connection.id
        Section {
            HStack(spacing: 10) {
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(.title2)
                    .foregroundStyle(Palette.yarn(connection.color))
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Thread").font(.headline)
                    Text("⌥-click a thread on the board to snip it")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }

        Section("Ties Together") {
            if let a = board.item(connection.from) {
                Button {
                    controller.selection = [a.id]
                    controller.selectedConnectionID = nil
                    controller.centerOn(a.center, animated: true)
                } label: {
                    Label(Self.label(for: a), systemImage: "pin")
                }
                .buttonStyle(.plain)
            }
            if let b = board.item(connection.to) {
                Button {
                    controller.selection = [b.id]
                    controller.selectedConnectionID = nil
                    controller.centerOn(b.center, animated: true)
                } label: {
                    Label(Self.label(for: b), systemImage: "pin")
                }
                .buttonStyle(.plain)
            }
        }

        Section("Color Code") {
            YarnColorPicker(selection: connection.color) { color in
                controller.setConnectionColor(id, color)
            }
        }

        Section("Hanging Tag") {
            TextField("e.g. Seen together 11:40 PM", text: controller.connectionBinding(id, \.tagText, fallback: "", actionName: "Edit Tag"))
            if connection.trimmedTag != nil {
                Button("Remove Tag") {
                    controller.mutate("Remove Tag") { $0.updateConnection(id) { $0.tag = nil } }
                }
            }
        }

        Section {
            Button(role: .destructive) {
                controller.snip(id, atScreenPoint: nil)
            } label: {
                Label("Snip Thread", systemImage: "scissors")
            }
        }
    }
}
