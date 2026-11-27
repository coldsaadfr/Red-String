import AppKit
import SwiftUI

/// Invisible AppKit anchor behind the canvas. It gives the controller a window/coordinate reference
/// and installs local event monitors for trackpad pan, pinch-zoom, ⌘-scroll zoom and board shortcuts
/// (Space-drag, Delete, ⌘V, Escape, arrow nudges) that SwiftUI doesn't expose on arbitrary views.
struct CanvasEventBridge: NSViewRepresentable {
    let controller: BoardController

    func makeNSView(context: Context) -> CanvasAnchorView {
        let view = CanvasAnchorView()
        view.controller = controller
        controller.hostView = view
        return view
    }

    func updateNSView(_ nsView: CanvasAnchorView, context: Context) {
        nsView.controller = controller
        controller.hostView = nsView
    }
}

final class CanvasAnchorView: NSView {
    weak var controller: BoardController?
    private var monitors: [Any] = []

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil { removeMonitors() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil, monitors.isEmpty { installMonitors() }
    }

    private func installMonitors() {
        if let pointer = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .magnify], handler: { [weak self] event in
            self?.handlePointer(event) ?? event
        }) {
            monitors.append(pointer)
        }
        if let keys = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp], handler: { [weak self] event in
            self?.handleKey(event) ?? event
        }) {
            monitors.append(keys)
        }
    }

    private func removeMonitors() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors.removeAll()
    }

    // MARK: Pointer

    private func handlePointer(_ event: NSEvent) -> NSEvent? {
        guard let controller, let window, event.window === window else { return event }
        guard controller.lightboxImageID == nil, controller.editing == nil else { return event }
        let point = convert(event.locationInWindow, from: nil)
        guard bounds.contains(point) else { return event }

        switch event.type {
        case .magnify:
            controller.zoom(by: 1 + event.magnification, around: point)
            return nil
        case .scrollWheel:
            let precise = event.hasPreciseScrollingDeltas
            if event.modifierFlags.contains(.command) || (!precise && event.modifierFlags.contains(.option)) {
                let delta = precise ? event.scrollingDeltaY : event.scrollingDeltaY * 8
                controller.zoom(by: exp(delta * 0.01), around: point)
            } else {
                let multiplier: CGFloat = precise ? 1 : 14
                controller.panBy(dx: event.scrollingDeltaX * multiplier, dy: event.scrollingDeltaY * multiplier)
            }
            return nil
        default:
            return event
        }
    }

    // MARK: Keyboard

    private func handleKey(_ event: NSEvent) -> NSEvent? {
        guard let controller, let window, event.window === window, window.isKeyWindow else { return event }
        let textEditing = window.firstResponder is NSTextView
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.function, .numericPad, .capsLock])

        if event.type == .keyUp {
            if event.keyCode == KeyCode.space, controller.spaceHeld {
                controller.spaceHeld = false
                return nil
            }
            return event
        }

        if event.keyCode == KeyCode.escape {
            if textEditing, controller.editing == nil, !controller.spotlightActive, controller.lightboxImageID == nil {
                return event
            }
            return controller.handleEscape() ? nil : event
        }

        guard !textEditing else { return event }

        switch event.keyCode {
        case KeyCode.space where flags.isEmpty:
            if !controller.spaceHeld { controller.spaceHeld = true }
            return nil
        case KeyCode.delete, KeyCode.forwardDelete:
            guard flags.isEmpty else { return event }
            return controller.deleteSelection() ? nil : event
        case KeyCode.left, KeyCode.right, KeyCode.up, KeyCode.down:
            guard !controller.selection.isEmpty, flags.subtracting(.shift).isEmpty else { return event }
            let step: CGFloat = flags.contains(.shift) ? 10 : 1
            switch event.keyCode {
            case KeyCode.left: controller.nudgeSelection(dx: -step, dy: 0)
            case KeyCode.right: controller.nudgeSelection(dx: step, dy: 0)
            case KeyCode.up: controller.nudgeSelection(dx: 0, dy: -step)
            default: controller.nudgeSelection(dx: 0, dy: step)
            }
            return nil
        default:
            break
        }

        if flags == .command, event.charactersIgnoringModifiers?.lowercased() == "v" {
            return controller.pasteFromPasteboard() ? nil : event
        }
        return event
    }

    private enum KeyCode {
        static let space: UInt16 = 49
        static let delete: UInt16 = 51
        static let forwardDelete: UInt16 = 117
        static let escape: UInt16 = 53
        static let left: UInt16 = 123
        static let right: UInt16 = 124
        static let down: UInt16 = 125
        static let up: UInt16 = 126
    }
}
