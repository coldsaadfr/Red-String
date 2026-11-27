import SwiftUI

/// The "Case Files" home window: start a board, open one, or pick up a recent or saved board.
struct HomeView: View {
    @State private var library = BoardLibrary.shared
    @State private var tab: HomeTab = .recent
    @State private var sortOrder: LibrarySortOrder = .lastOpened
    @State private var query = ""
    @State private var errorMessage: String?

    @Environment(\.newDocument) private var newDocument
    @Environment(\.openDocument) private var openDocument
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        HStack(spacing: 0) {
            HomeSidebar(
                newBoard: newBoard,
                openBoard: openBoard,
                openSample: openSample
            )
            .frame(width: 290)

            Rectangle()
                .fill(Color.black.opacity(0.6))
                .frame(width: 1)

            VStack(spacing: 0) {
                header
                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(height: 1)
                content
            }
            .background(NoirBackdrop())
        }
        .frame(minWidth: 860, minHeight: 540)
        .ignoresSafeArea()
        // The home window is always in Midnight Noir, whatever the system appearance.
        .environment(\.colorScheme, .dark)
        .background(WindowConfigurator { window in
            if window.appearance?.name != .darkAqua {
                window.appearance = NSAppearance(named: .darkAqua)
            }
            window.backgroundColor = NSColor(red: 0.075, green: 0.08, blue: 0.095, alpha: 1)
        })
        .onAppear {
            HomeWindow.register(openWindow)
        }
        .task { await library.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            Task { await library.refresh() }
        }
        .alert("Couldn't open the board", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            Picker("Show", selection: $tab) {
                ForEach(HomeTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 230)

            Spacer()

            if tab == .all {
                Picker("Sort", selection: $sortOrder) {
                    ForEach(LibrarySortOrder.allCases) { order in
                        Text(order.displayName).tag(order)
                    }
                }
                .pickerStyle(.menu)
                .fixedSize()
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search boards", text: $query)
                    .textFieldStyle(.plain)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(width: 210)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
        }
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 14)
    }

    // MARK: Grid

    private var visibleEntries: [LibraryEntry] {
        let base = tab == .recent ? library.recent : library.sorted(by: sortOrder)
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return base }
        return base.filter { entry in
            entry.displayName.localizedCaseInsensitiveContains(q)
                || (library.summaries[entry.path]?.caseTitle.localizedCaseInsensitiveContains(q) ?? false)
        }
    }

    @ViewBuilder
    private var content: some View {
        let entries = visibleEntries
        if library.entries.isEmpty {
            HomeEmptyState(openSample: openSample, newBoard: newBoard)
        } else if entries.isEmpty {
            ContentUnavailableView.search(text: query)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(tab == .recent ? "Recently opened" : "\(entries.count) saved \(entries.count == 1 ? "board" : "boards")")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if tab == .all, !library.missing.isEmpty {
                            Button("Remove Missing Boards") { library.removeMissing() }
                                .buttonStyle(.link)
                                .font(.subheadline)
                        }
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 210, maximum: 290), spacing: 18)], spacing: 20) {
                        ForEach(entries) { entry in
                            BoardCard(
                                entry: entry,
                                summary: library.summaries[entry.path],
                                thumbnail: library.thumbnails[entry.path],
                                isMissing: library.missing.contains(entry.path),
                                open: { open(entry) },
                                reveal: { reveal(entry) },
                                remove: { library.remove(entry) }
                            )
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
            }
        }
    }

    // MARK: Actions

    private func newBoard() {
        newDocument { BoardDocument() }
        dismissWindow(id: HomeWindow.id)
    }

    private func openSample() {
        newDocument { BoardDocument(board: SampleCase.makeBoard()) }
        dismissWindow(id: HomeWindow.id)
    }

    private func openBoard() {
        NSDocumentController.shared.openDocument(nil)
    }

    private func open(_ entry: LibraryEntry) {
        Task {
            do {
                try await library.open(entry, using: openDocument)
                dismissWindow(id: HomeWindow.id)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func reveal(_ entry: LibraryEntry) {
        guard let url = library.accessibleURL(for: entry, keepAccess: false) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}

enum HomeTab: String, CaseIterable, Identifiable {
    case recent
    case all

    var id: String { rawValue }
    var title: String { self == .recent ? "Recent" : "All Saved Boards" }
}

// MARK: - Sidebar

private struct HomeSidebar: View {
    let newBoard: () -> Void
    let openBoard: () -> Void
    let openSample: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 92, height: 92)
                .shadow(color: .black.opacity(0.45), radius: 8, y: 4)
                .padding(.bottom, 14)

            Text("Red String")
                .font(.custom("Courier New Bold", size: 30))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.6), radius: 3, y: 1)
            Text("Pin the evidence. Connect the dots.")
                .font(.custom("Noteworthy", size: 14))
                .foregroundStyle(.white.opacity(0.85))
                .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
                .padding(.top, 2)

            VStack(spacing: 10) {
                HomeActionButton(symbol: "plus.rectangle.on.rectangle", title: "New Board", detail: "An empty corkboard", shortcut: "⌘N", action: newBoard)
                HomeActionButton(symbol: "folder", title: "Open Board…", detail: "Find a .redstring file", shortcut: "⌘O", action: openBoard)
                HomeActionButton(symbol: "magnifyingglass", title: "Sample Case", detail: "Harbor Clocktower Mystery", shortcut: nil, action: openSample)
            }
            .padding(.top, 28)

            Spacer(minLength: 16)

            Text("Tip: drag photos from Finder straight onto a board.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.75))
                .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
        }
        .padding(.horizontal, 24)
        .padding(.top, 46)
        .padding(.bottom, 22)
        .frame(maxHeight: .infinity, alignment: .top)
        .background {
            ZStack {
                Image(nsImage: Textures.noir)
                    .resizable(resizingMode: .tile)
                // A single desk lamp over the board, falling off into the dark.
                RadialGradient(
                    colors: [Color(red: 1, green: 0.86, blue: 0.62).opacity(0.13), .clear],
                    center: UnitPoint(x: 0.35, y: 0.12), startRadius: 10, endRadius: 360
                )
                RadialGradient(
                    colors: [.clear, Color.black.opacity(0.55)],
                    center: UnitPoint(x: 0.4, y: 0.3), startRadius: 120, endRadius: 560
                )
                SidebarThread()
            }
        }
    }
}

private struct HomeActionButton: View {
    let symbol: String
    let title: String
    let detail: String
    let shortcut: String?
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Palette.yarn(.crimson).gradient))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if let shortcut {
                    Text(shortcut)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Color.white.opacity(hovering ? 0.5 : 0.15), lineWidth: 1))
            .shadow(color: .black.opacity(hovering ? 0.4 : 0.25), radius: hovering ? 8 : 4, y: hovering ? 4 : 2)
            .scaleEffect(hovering ? 1.015 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
    }
}

// MARK: - Cards

private struct BoardCard: View {
    let entry: LibraryEntry
    let summary: BoardSummary?
    let thumbnail: NSImage?
    let isMissing: Bool
    let open: () -> Void
    let reveal: () -> Void
    let remove: () -> Void

    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            preview
                .aspectRatio(16 / 10, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.white.opacity(hovering ? 0.28 : 0.1), lineWidth: 1))
                .shadow(color: .black.opacity(hovering ? 0.6 : 0.4), radius: hovering ? 12 : 5, y: hovering ? 6 : 3)

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.displayName)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if let summary {
                    Text(details(summary))
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 2)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 13).fill(Color.white.opacity(hovering ? 0.07 : 0)))
        .contentShape(RoundedRectangle(cornerRadius: 13))
        .opacity(isMissing ? 0.55 : 1)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .onTapGesture { if !isMissing { open() } }
        .help(entry.path)
        .contextMenu {
            Button("Open") { open() }.disabled(isMissing)
            Button("Show in Finder") { reveal() }.disabled(isMissing)
            Divider()
            Button("Remove from List", role: .destructive) { remove() }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if !isMissing { open() } }
    }

    @ViewBuilder
    private var preview: some View {
        ZStack {
            Image(nsImage: Textures.board(summary?.theme ?? .midnightNoir))
                .resizable(resizingMode: .tile)
            if let thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
            } else if isMissing {
                Label("Missing", systemImage: "questionmark.folder")
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.regularMaterial, in: Capsule())
            } else {
                ProgressView().controlSize(.small)
            }
        }
    }

    private var subtitle: String {
        guard let summary else { return isMissing ? "Moved or deleted" : "Loading…" }
        let caseTitle = summary.caseTitle.trimmingCharacters(in: .whitespaces)
        if let modified = summary.modified {
            let when = modified.formatted(.relative(presentation: .named))
            return caseTitle.isEmpty || caseTitle == entry.displayName ? "Edited \(when)" : "\(caseTitle) · \(when)"
        }
        return caseTitle
    }

    private func details(_ s: BoardSummary) -> String {
        var parts = ["\(s.itemCount) \(s.itemCount == 1 ? "item" : "items")"]
        if s.photoCount > 0 { parts.append("\(s.photoCount) \(s.photoCount == 1 ? "photo" : "photos")") }
        parts.append("\(s.threadCount) \(s.threadCount == 1 ? "thread" : "threads")")
        return parts.joined(separator: " · ")
    }
}

// MARK: - Empty state

private struct HomeEmptyState: View {
    let openSample: () -> Void
    let newBoard: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            ZStack(alignment: .top) {
                IndexCardSheet()
                    .frame(width: 260, height: 150)
                    .overlay(alignment: .top) {
                        // Title above the index card's red rule, handwriting on the blue lines below it.
                        VStack(spacing: 0) {
                            Text("NO CASE FILES YET")
                                .font(.custom("Courier New Bold", size: 16))
                                .frame(height: 30)
                                .padding(.top, 13)
                            Text("Boards you save will be\nfiled here.")
                                .font(.custom("Bradley Hand", size: 16))
                                .multilineTextAlignment(.center)
                                .padding(.top, 14)
                        }
                        .foregroundStyle(Color(red: 0.15, green: 0.15, blue: 0.22))
                    }
                    .rotationEffect(.degrees(-2))
                    .boardShadow(lifted: false)
                PushpinView(color: .red, size: 18).offset(x: -96, y: 6)
            }
            .padding(24)
            .background(
                Image(nsImage: Textures.noir)
                    .resizable(resizingMode: .tile)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
            )

            HStack(spacing: 10) {
                Button(action: openSample) {
                    Label("Open the Sample Case", systemImage: "magnifyingglass")
                }
                .buttonStyle(.borderedProminent)
                .tint(Palette.yarn(.crimson))
                Button(action: newBoard) {
                    Label("New Board", systemImage: "plus")
                }
            }
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Noir surroundings

/// The dark felt backdrop of the home window's main area, lit by a dim lamp from above.
private struct NoirBackdrop: View {
    var body: some View {
        ZStack {
            Color(red: 0.075, green: 0.08, blue: 0.095)
            Image(nsImage: Textures.noir)
                .resizable(resizingMode: .tile)
                .opacity(0.45)
            RadialGradient(
                colors: [Color(red: 1, green: 0.86, blue: 0.62).opacity(0.06), .clear],
                center: UnitPoint(x: 0.5, y: 0), startRadius: 20, endRadius: 520
            )
            RadialGradient(
                colors: [.clear, Color.black.opacity(0.45)],
                center: .center, startRadius: 220, endRadius: 760
            )
        }
    }
}

/// A red thread strung across the bottom of the sidebar between two pins.
private struct SidebarThread: View {
    var body: some View {
        GeometryReader { geo in
            let a = CGPoint(x: 26, y: geo.size.height - 92)
            let b = CGPoint(x: geo.size.width - 30, y: geo.size.height - 120)
            let curve = YarnCurve(hanging: a, to: b, slack: 0.8)
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    YarnRenderer.drawBoardStrings([(curve, .crimson, 0.9, false)], in: ctx, scale: 1)
                }
                PushpinView(color: .red, size: 16).position(a)
                PushpinView(color: .white, size: 16).position(b)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Gives SwiftUI content access to its hosting window. `configure` runs once, when the view joins
/// a window, and never during SwiftUI updates: changing a window's appearance makes SwiftUI update
/// the view again, so doing it on every update would loop forever.
struct WindowConfigurator: NSViewRepresentable {
    let configure: @MainActor (NSWindow) -> Void

    func makeNSView(context: Context) -> ConfiguringView {
        ConfiguringView(configure: configure)
    }

    func updateNSView(_ nsView: ConfiguringView, context: Context) {}

    final class ConfiguringView: NSView {
        private let configure: @MainActor (NSWindow) -> Void
        private weak var configuredWindow: NSWindow?

        init(configure: @escaping @MainActor (NSWindow) -> Void) {
            self.configure = configure
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, window !== configuredWindow else { return }
            configuredWindow = window
            configure(window)
        }
    }
}
