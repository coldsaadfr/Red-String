import SwiftUI

// MARK: - Floating toolbar

/// Frosted-glass capsule floating over the board.
struct FloatingToolbar: View {
    let board: Board
    let controller: BoardController

    @Environment(\.openWindow) private var openWindow

    var body: some View {
        HStack(spacing: 2) {
            ToolbarIconButton(symbol: "house", help: "Case Files: all your boards (⇧⌘1)") {
                openWindow(id: HomeWindow.id)
            }
            SaveStatusButton(controller: controller)

            ToolbarDivider()

            Menu {
                ForEach(PaperStyle.allCases) { style in
                    if style == .sticky {
                        Menu {
                            ForEach(StickyColor.allCases) { color in
                                Button(color.displayName) { controller.addPaper(.sticky, stickyColor: color) }
                            }
                        } label: {
                            Label(style.displayName, systemImage: style.symbolName)
                        }
                    } else {
                        Button {
                            controller.addPaper(style)
                        } label: {
                            Label(style.displayName, systemImage: style.symbolName)
                        }
                    }
                }
            } label: {
                Label("Add Paper", systemImage: "doc.badge.plus")
                    .labelStyle(.iconOnly)
                    .frame(width: 34, height: 28)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.visible)
            .fixedSize()
            .help("Add a paper document")

            ToolbarIconButton(symbol: "photo.badge.plus", help: "Import Photos (⇧⌘I)") {
                controller.importPhotos()
            }

            ToolbarDivider()

            ToolbarIconButton(
                symbol: "point.3.connected.trianglepath.dotted",
                help: "String-Connect Mode (⌘K) — drag from one item to another",
                isOn: controller.connectMode,
                tint: Palette.yarn(controller.activeYarnColor)
            ) {
                controller.connectMode.toggle()
            }
            Menu {
                ForEach(YarnColor.allCases) { color in
                    Button {
                        controller.activeYarnColor = color
                    } label: {
                        Label {
                            Text(color == controller.activeYarnColor ? "\(color.displayName) — \(color.meaning)  ✓" : "\(color.displayName) — \(color.meaning)")
                        } icon: {
                            Image(nsImage: Palette.yarnSwatch(color))
                        }
                    }
                }
            } label: {
                Circle()
                    .fill(Palette.yarn(controller.activeYarnColor))
                    .overlay(Circle().strokeBorder(Palette.yarnDark(controller.activeYarnColor), lineWidth: 1.5))
                    .frame(width: 14, height: 14)
                    .frame(width: 22, height: 28)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Color for new threads")

            ToolbarDivider()

            ToolbarIconButton(symbol: "arrow.uturn.backward", help: "Undo (⌘Z)", enabled: controller.canUndo) {
                controller.undo()
            }
            ToolbarIconButton(symbol: "arrow.uturn.forward", help: "Redo (⇧⌘Z)", enabled: controller.canRedo) {
                controller.redo()
            }

            ToolbarDivider()

            Picker("Theme", selection: Binding(get: { board.theme }, set: { controller.setTheme($0) })) {
                ForEach(BoardTheme.allCases) { theme in
                    Text(theme.shortName).tag(theme)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .help("Board theme: Classic Cork or Midnight Noir")

            ToolbarDivider()

            ToolbarIconButton(symbol: "magnifyingglass", help: "Evidence Spotlight (⌘F)", isOn: controller.spotlightActive) {
                if controller.spotlightActive { controller.closeSpotlight() } else { controller.toggleSpotlight() }
            }
            ToolbarIconButton(symbol: "map", help: "Mini-Map (⇧⌘M)", isOn: controller.showMiniMap) {
                controller.showMiniMap.toggle()
            }

            ToolbarDivider()

            ToolbarIconButton(symbol: "minus.magnifyingglass", help: "Zoom Out (⌘-)") { controller.zoomOut() }
            Button {
                controller.actualSize()
            } label: {
                Text("\(Int((controller.zoom * 100).rounded()))%")
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .frame(width: 42, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Actual Size (⌘1)")
            ToolbarIconButton(symbol: "plus.magnifyingglass", help: "Zoom In (⌘=)") { controller.zoomIn() }
            ToolbarIconButton(symbol: "arrow.up.left.and.arrow.down.right", help: "Zoom to Fit All Evidence (⌘0)") {
                controller.zoomToFit()
            }

            ToolbarDivider()

            ToolbarIconButton(symbol: "sidebar.right", help: "Inspector (⌥⌘I)", isOn: controller.showInspector) {
                withAnimation { controller.showInspector.toggle() }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8))
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
    }
}

struct ToolbarIconButton: View {
    let symbol: String
    let help: String
    var isOn = false
    var enabled = true
    var tint: Color = .accentColor
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(isOn ? Color.white : Color.primary)
                .frame(width: 32, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(isOn ? AnyShapeStyle(tint) : AnyShapeStyle(Color.primary.opacity(hovering ? 0.1 : 0)))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .onHover { hovering = $0 }
        .help(help)
    }
}

private struct ToolbarDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.15))
            .frame(width: 1, height: 20)
            .padding(.horizontal, 4)
    }
}

// MARK: - Evidence Spotlight

struct SpotlightBar: View {
    let board: Board
    let controller: BoardController

    @FocusState private var focused: Bool

    var body: some View {
        let matches = controller.spotlightMatches(in: board)
        HStack(spacing: 8) {
            Image(systemName: "flashlight.on.fill")
                .foregroundStyle(.yellow)
            TextField("Search evidence, captions, stamps, tags…", text: Binding(
                get: { controller.spotlightQuery },
                set: { controller.spotlightQuery = $0 }
            ))
            .textFieldStyle(.plain)
            .font(.system(size: 14))
            .frame(width: 280)
            .focused($focused)
            .onSubmit { focusFirstMatch(matches) }
            if let matches {
                Text("\(matches.count) of \(board.items.count)")
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Button {
                controller.closeSpotlight()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Close Spotlight (Esc)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.yellow.opacity(0.45), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 12, y: 5)
        .onAppear { focused = true }
        .onChange(of: controller.spotlightFocusToken) { focused = true }
    }

    private func focusFirstMatch(_ matches: Set<UUID>?) {
        guard let matches, let first = board.items.first(where: { matches.contains($0.id) }) else { return }
        controller.centerOn(first.center, animated: true)
    }
}

// MARK: - Empty state

struct EmptyBoardView: View {
    let controller: BoardController

    var body: some View {
        VStack(spacing: 14) {
            Text("No evidence pinned yet")
                .font(.custom("Marker Felt", size: 26))
                .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.18))
            Text("Drop photos from Finder, paste with ⌘V,\nor double-click the board for a sticky note.")
                .font(.custom("Noteworthy", size: 14))
                .multilineTextAlignment(.center)
                .foregroundStyle(Color(red: 0.2, green: 0.2, blue: 0.28))
            HStack(spacing: 10) {
                Button {
                    controller.loadSampleMystery()
                } label: {
                    Label("Load Sample Mystery", systemImage: "magnifyingglass.circle")
                }
                .buttonStyle(.borderedProminent)
                .tint(Palette.yarn(.crimson))
                Button {
                    controller.addPaper(.typewriter)
                } label: {
                    Label("New Note", systemImage: "doc.text")
                }
                Button {
                    controller.importPhotos()
                } label: {
                    Label("Import Photos", systemImage: "photo")
                }
            }
            .controlSize(.large)
        }
        .padding(.horizontal, 34)
        .padding(.top, 34)
        .padding(.bottom, 28)
        .background(IndexCardSheet())
        .rotationEffect(.degrees(-1.2))
        .boardShadow(lifted: false)
        .overlay(alignment: .top) {
            PushpinView(color: .red, size: 20).offset(y: 8)
        }
    }
}

/// Small hint shown while String-Connect mode is armed.
struct ConnectModeBanner: View {
    let controller: BoardController

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(Palette.yarn(controller.activeYarnColor))
                .frame(width: 10, height: 10)
            Text(controller.pendingString == nil ? "String-Connect: drag from one item to another" : "Release over a pin or item to tie the thread")
                .font(.system(size: 12, weight: .medium))
            Button("Done") { controller.connectMode = false }
                .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.3), radius: 8, y: 3)
    }
}
