import AppKit
import SwiftUI

enum SaveState: Equatable {
    /// A new board that has never been written to disk.
    case neverSaved
    /// Saved before, with changes not yet written (they autosave a few seconds after you pause).
    case edited
    /// Everything is on disk.
    case saved
    /// The file is locked or read-only, so changes can't be saved to it.
    case locked
}

/// Bridges the board window to its AppKit document for saving, unlocking and status.
extension BoardController {
    /// The AppKit document behind this window (SwiftUI's DocumentGroup is built on NSDocument).
    var platformDocument: NSDocument? {
        window.flatMap { NSDocumentController.shared.document(for: $0) }
    }

    /// Re-reads the document's state. Only assigns when something changed, so it's cheap to call often.
    func refreshSaveState() {
        guard let doc = platformDocument else { return }
        let url = doc.fileURL
        let state: SaveState
        if let url {
            let writable = FileManager.default.isWritableFile(atPath: url.path)
            if doc.isLocked || !writable {
                state = .locked
            } else {
                state = doc.isDocumentEdited ? .edited : .saved
            }
        } else {
            state = .neverSaved
        }
        if state != saveState { saveState = state }
        if url != documentURL {
            documentURL = url
            // Newly saved, moved or renamed: keep the home window's list (and its bookmark) current.
            if let url { BoardLibrary.shared.record(url) }
        }
    }

    /// SwiftUI normally learns that a board changed from its undo manager. But once a new board has
    /// been saved for the first time (Save As), that link stops working: later edits never mark the
    /// document as edited, so they were neither autosaved nor saved on close. After each change, once
    /// the undo group has closed, make sure the document knows, and tell it directly if it doesn't.
    func ensureDocumentKnowsItChanged() {
        guard let doc = platformDocument else { return }
        DispatchQueue.main.async { [weak self, weak doc] in
            MainActor.assumeIsolated {
                guard let doc else { return }
                if !doc.isDocumentEdited {
                    doc.updateChangeCount(.changeDone)
                }
                self?.refreshSaveState()
            }
        }
    }

    /// Saves now. A board that has never been saved asks where to put it.
    func saveDocument() {
        endEditing()
        platformDocument?.save(nil)
    }

    /// Unlocks a locked board so it can be edited and saved in place.
    func unlockDocument() {
        guard let doc = platformDocument else { return }
        doc.unlock { [weak self] error in
            Task { @MainActor in
                if let error { NSAlert(error: error).runModal() }
                self?.refreshSaveState()
            }
        }
    }

    /// Makes an editable, untitled copy of the board.
    func duplicateDocument() {
        platformDocument?.duplicate(nil)
    }
}

/// The save indicator in the board toolbar.
struct SaveStatusButton: View {
    let controller: BoardController

    var body: some View {
        switch controller.saveState {
        case .neverSaved:
            Button {
                controller.saveDocument()
            } label: {
                Label("Save…", systemImage: "square.and.arrow.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(Capsule().fill(Palette.yarn(.crimson)))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help("This board hasn't been saved yet. Save it to keep it and find it again on the home page (⌘S).")

        case .edited:
            Button {
                controller.saveDocument()
            } label: {
                HStack(spacing: 5) {
                    Circle().fill(Color.orange).frame(width: 7, height: 7)
                    Text("Edited")
                }
                .font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 8)
                .frame(height: 24)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help("Changes save automatically when you pause. Click or press ⌘S to save now.")

        case .saved:
            Label("Saved", systemImage: "checkmark.circle.fill")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .frame(height: 24)
                .help(controller.documentURL.map { "Saved to \($0.path)" } ?? "Saved")

        case .locked:
            Button {
                controller.unlockDocument()
            } label: {
                Label("Locked", systemImage: "lock.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 8)
                    .frame(height: 24)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help("This board is locked, so changes can't be saved. Click to unlock it.")
        }
    }
}

/// Shown across the bottom of a board that can't be saved in place.
struct LockedBoardBanner: View {
    let controller: BoardController

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Palette.yarn(.amber))
            VStack(alignment: .leading, spacing: 2) {
                Text("This board is locked")
                    .font(.system(size: 13, weight: .semibold))
                Text("Unlock it to keep editing, or make an editable copy.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            Button("Duplicate") { controller.duplicateDocument() }
            Button("Unlock") { controller.unlockDocument() }
                .buttonStyle(.borderedProminent)
                .tint(Palette.yarn(.crimson))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: 560)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.white.opacity(0.2), lineWidth: 0.8))
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
    }
}
