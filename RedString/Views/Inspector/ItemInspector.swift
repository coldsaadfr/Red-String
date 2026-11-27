import SwiftUI

struct ItemInspector: View {
    let item: BoardItem
    let controller: BoardController

    var body: some View {
        let id = item.id

        Section {
            HStack(spacing: 10) {
                Image(systemName: item.isPaper ? item.paperStyle.symbolName : "photo")
                    .font(.title2)
                    .foregroundStyle(Palette.pin(item.pinColor))
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.kindName).font(.headline)
                    Text(item.isPaper ? "Double-click on the board to edit in place" : "Double-click to open the lightbox")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }

        switch item.content {
        case .paper(let paper):
            Section("Document") {
                Picker("Paper", selection: controller.itemBinding(id, \.paperStyle, fallback: .typewriter, actionName: "Change Paper Style")) {
                    ForEach(PaperStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                if paper.style == .sticky {
                    Picker("Color", selection: controller.itemBinding(id, \.stickyColor, fallback: .yellow, actionName: "Change Sticky Color")) {
                        ForEach(StickyColor.allCases) { color in
                            Text(color.displayName).tag(color)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                FontPicker(label: "Font", selection: item.font, boardDefault: controller.board.defaultFont) { font in
                    controller.setFont(font, for: [id])
                }
                TextField("Title", text: controller.itemBinding(id, \.title, fallback: "", actionName: "Edit Title"), axis: .vertical)
                    .lineLimit(1...3)
                TextField("Body", text: controller.itemBinding(id, \.body, fallback: "", actionName: "Edit Note"), axis: .vertical)
                    .lineLimit(4...14)
                Button {
                    controller.beginEditing(item, focus: .body)
                } label: {
                    Label("Edit on Board", systemImage: "pencil.line")
                }
            }

        case .photo(let photo):
            Section("Photo") {
                Picker("Frame", selection: controller.itemBinding(id, \.photoFrame, fallback: .polaroid, actionName: "Change Frame")) {
                    ForEach(PhotoFrame.allCases) { frame in
                        Text(frame.displayName).tag(frame)
                    }
                }
                .pickerStyle(.segmented)
                if photo.frame == .glossy {
                    Picker("Mount", selection: controller.itemBinding(id, \.photoMount, fallback: .tape, actionName: "Change Mount")) {
                        ForEach(PhotoMount.allCases) { mount in
                            Text(mount.displayName).tag(mount)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                TextField("Caption", text: controller.itemBinding(id, \.caption, fallback: "", actionName: "Edit Caption"), axis: .vertical)
                    .lineLimit(1...3)
                if photo.frame == .polaroid {
                    FontPicker(label: "Caption Font", selection: item.font, boardDefault: controller.board.defaultFont, sample: photo.caption.isEmpty ? "Tower service door" : photo.caption) { font in
                        controller.setFont(font, for: [id])
                    }
                }
                HStack {
                    Button(photo.imageID == nil ? "Choose Photo…" : "Replace…") {
                        controller.replaceImage(for: id)
                    }
                    if let imageID = photo.imageID {
                        Button("View Full Size") { controller.lightboxImageID = imageID }
                    }
                }
            }
        }

        Section("Placement") {
            LabeledContent("Tilt") {
                HStack {
                    Slider(value: controller.itemBinding(id, \.rotation, fallback: 0, actionName: "Rotate"), in: -30...30)
                    Text(String(format: "%+.1f°", item.rotation))
                        .font(.system(.caption, design: .monospaced))
                        .frame(width: 48, alignment: .trailing)
                }
            }
            Button("Straighten") { controller.straighten([id]) }
            Picker("Pushpin", selection: controller.itemBinding(id, \.pinColor, fallback: .red, actionName: "Change Pin")) {
                ForEach(PinColor.allCases) { color in
                    Text(color.displayName).tag(color)
                }
            }
            HStack {
                Button("Bring to Front") { controller.bringToFront([id]) }
                Button("Send to Back") { controller.sendToBack([id]) }
            }
        }

        StampTool(ids: [id], hasStamp: item.stamp != nil, controller: controller)

        let threads = controller.board.connections.filter { $0.touches(id) }
        if !threads.isEmpty {
            Section("Threads (\(threads.count))") {
                ForEach(threads) { thread in
                    let otherID = thread.from == id ? thread.to : thread.from
                    Button {
                        controller.selectConnection(thread.id)
                    } label: {
                        HStack {
                            Capsule().fill(Palette.yarn(thread.color)).frame(width: 18, height: 4)
                            Text(controller.board.item(otherID).map(ConnectionInspector.label(for:)) ?? "Unknown")
                                .lineLimit(1)
                            Spacer()
                            if let tag = thread.trimmedTag {
                                Text(tag).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }

        Section {
            Button("Delete Evidence", role: .destructive) {
                controller.selection = [id]
                controller.deleteSelection()
            }
        }
    }
}
