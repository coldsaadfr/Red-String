import SwiftUI

@main
struct RedStringApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var menuBar = MenuBarSettings.shared

    init() {
        // With iCloud Drive enabled, document apps launch into an Open panel. Red String opens
        // its own home window instead, which lists recent and saved boards.
        UserDefaults.standard.register(defaults: ["NSShowAppCentricOpenPanelInsteadOfUntitledFile": false])
    }

    var body: some Scene {
        // Declared first so it's the window shown at launch.
        Window("Red String", id: HomeWindow.id) {
            HomeView()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 940, height: 600)
        .defaultPosition(.center)
        .commandsRemoved()

        DocumentGroup(newDocument: { BoardDocument() }) { configuration in
            BoardWindowView(document: configuration.document, fileURL: configuration.fileURL, isEditable: configuration.isEditable)
        }
        .defaultSize(width: 1440, height: 900)
        .commands {
            BoardCommands()
        }

        // Bound to MenuBarSettings rather than @AppStorage: showing a status item writes macOS's own
        // status-item defaults, which would re-trigger an @AppStorage binding in an endless loop.
        MenuBarExtra(isInserted: Binding(get: { menuBar.showIcon }, set: { menuBar.setShowIcon($0) })) {
            MenuBarMenu()
        } label: {
            Image(nsImage: MenuBarIcon.image)
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Document apps don't show their other windows at launch. If no board was restored, open the
    /// home window through its Window ▸ Case Files menu item once launch settles.
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            guard !NSApp.windows.contains(where: { $0.isVisible && $0.canBecomeMain }) else { return }
            if let item = Self.menuItem(titled: "Case Files", in: NSApp.mainMenu), let menu = item.menu {
                menu.performActionForItem(at: menu.index(of: item))
            }
        }
    }

    private static func menuItem(titled title: String, in menu: NSMenu?) -> NSMenuItem? {
        guard let menu else { return nil }
        for item in menu.items {
            if item.title == title { return item }
            if let found = menuItem(titled: title, in: item.submenu) { return found }
        }
        return nil
    }

    /// The home window replaces the empty untitled board at launch.
    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        false
    }

    /// Clicking the Dock icon with no windows open brings back the home window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            HomeWindow.show()
            return false
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        HomeWindow.appWillTerminate()
    }
}
