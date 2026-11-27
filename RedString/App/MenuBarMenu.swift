import SwiftUI

/// Whether Red String shows its icon in the menu bar. Toggled in Settings or from the menu itself.
/// It only notifies observers when the value actually changes, and it doesn't watch user defaults,
/// so the status item's own bookkeeping can't feed back into it.
@MainActor
@Observable
final class MenuBarSettings {
    static let shared = MenuBarSettings()
    private static let key = "RedString.showMenuBarIcon"

    private(set) var showIcon: Bool

    private init() {
        UserDefaults.standard.register(defaults: [Self.key: true])
        showIcon = UserDefaults.standard.bool(forKey: Self.key)
    }

    func setShowIcon(_ value: Bool) {
        guard value != showIcon else { return }
        showIcon = value
        UserDefaults.standard.set(value, forKey: Self.key)
    }
}

/// The menu bar glyph: a leaning pushpin with a thread sagging away to a second pin.
/// Drawn as a template image so macOS tints it for light and dark menu bars.
enum MenuBarIcon {
    @MainActor static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 23, height: 16), flipped: true) { _ in
            NSColor.black.set()

            // The pushpin, drawn upright with its needle tip at the origin, then leaned back.
            let pin = NSBezierPath()
            pin.append(NSBezierPath(roundedRect: NSRect(x: -3.4, y: -14.2, width: 6.8, height: 2.6), xRadius: 1.3, yRadius: 1.3)) // cap
            let body = NSBezierPath()
            body.move(to: NSPoint(x: -1.9, y: -11.8))
            body.line(to: NSPoint(x: 1.9, y: -11.8))
            body.line(to: NSPoint(x: 1.5, y: -7.4))
            body.line(to: NSPoint(x: -1.5, y: -7.4))
            body.close()
            pin.append(body) // grip
            pin.append(NSBezierPath(roundedRect: NSRect(x: -3.6, y: -7.6, width: 7.2, height: 2.0), xRadius: 0.9, yRadius: 0.9)) // flange
            pin.append(NSBezierPath(rect: NSRect(x: -0.55, y: -5.8, width: 1.1, height: 5.8))) // needle

            let place = AffineTransform(translationByX: 8.6, byY: 15.6)
            var lean = AffineTransform(rotationByDegrees: -22)
            lean.append(place)
            pin.transform(using: lean)
            pin.fill()

            // The thread, tied at the flange and sagging off to a second, smaller pin head.
            let tie = NSPoint(x: 7.8, y: 9.5)
            let end = NSPoint(x: 20.2, y: 6)
            let thread = NSBezierPath()
            thread.move(to: tie)
            thread.curve(to: end, controlPoint1: NSPoint(x: 12, y: 15.5), controlPoint2: NSPoint(x: 17.2, y: 13))
            thread.lineWidth = 1.3
            thread.lineCapStyle = .round
            thread.stroke()
            NSBezierPath(ovalIn: NSRect(x: end.x - 2.3, y: end.y - 2.3, width: 4.6, height: 4.6)).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Red String"
        return image
    }()
}

/// The menu shown from the menu bar icon: quick ways to start, open or return to a board.
struct MenuBarMenu: View {
    @State private var library = BoardLibrary.shared

    @Environment(\.newDocument) private var newDocument
    @Environment(\.openDocument) private var openDocument
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("New Board") {
            bringForward()
            newDocument { BoardDocument() }
        }
        Button("Open Board…") {
            bringForward()
            NSDocumentController.shared.openDocument(nil)
        }
        Button("Open the Sample Case") {
            bringForward()
            newDocument { BoardDocument(board: SampleCase.makeBoard()) }
        }

        Divider()

        let recent = Array(library.recent.prefix(8))
        if recent.isEmpty {
            Text("No Recent Boards")
        } else {
            Section("Recent Boards") {
                ForEach(recent) { entry in
                    Button(entry.displayName) { open(entry) }
                }
            }
        }

        Divider()

        Button("Show Case Files") {
            bringForward()
            openWindow(id: HomeWindow.id)
        }
        SettingsLink {
            Text("Settings…")
        }
        Button("Hide Menu Bar Icon") { MenuBarSettings.shared.setShowIcon(false) }

        Divider()

        Button("Quit Red String") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    private func bringForward() {
        NSApp.activate()
    }

    private func open(_ entry: LibraryEntry) {
        bringForward()
        Task {
            do {
                try await library.open(entry, using: openDocument)
            } catch {
                let alert = NSAlert(error: error)
                alert.messageText = "Couldn't open the board"
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
        }
    }
}

/// Red String ▸ Settings.
struct SettingsView: View {
    @State private var menuBar = MenuBarSettings.shared

    var body: some View {
        Form {
            Toggle("Show Red String in the menu bar", isOn: Binding(get: { menuBar.showIcon }, set: { menuBar.setShowIcon($0) }))
            Text("The menu bar icon lets you start a board, open the sample case, or jump back into a recent board from any app.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }
}
