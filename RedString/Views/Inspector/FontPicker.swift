import SwiftUI

/// Chooses a font, with a live sample line underneath. When `boardDefault` is given, the first
/// option follows the board's default font (the item stores nil).
struct FontPicker: View {
    let label: String
    let selection: BoardFont?
    var boardDefault: BoardFont? = nil
    var sample = "Seen together at 11:40 PM"
    let onSelect: (BoardFont?) -> Void

    var body: some View {
        let effective = selection ?? boardDefault ?? .default
        VStack(alignment: .leading, spacing: 6) {
            Picker(label, selection: Binding(get: { selection }, set: { onSelect($0) })) {
                if let boardDefault {
                    Text("Board Default (\(boardDefault.displayName))").tag(BoardFont?.none)
                    Divider()
                }
                ForEach(BoardFont.allCases) { font in
                    Text(font.displayName).tag(BoardFont?.some(font))
                }
            }
            if effective == .paperOriginals {
                Text("Each paper keeps its own typewriter or handwritten face.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                // A labelled preview, so the sample doesn't read as stray board text.
                HStack(spacing: 8) {
                    Text("PREVIEW")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.tertiary)
                    Text(sample)
                        .font(effective.font(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }
}

/// The same choices as a menu, for context menus and the menu bar.
struct FontMenuItems: View {
    let selection: BoardFont?
    var boardDefault: BoardFont? = nil
    let onSelect: (BoardFont?) -> Void

    var body: some View {
        if let boardDefault {
            Toggle("Board Default (\(boardDefault.displayName))", isOn: Binding(get: { selection == nil }, set: { if $0 { onSelect(nil) } }))
            Divider()
        }
        ForEach(BoardFont.allCases) { font in
            Toggle(font.displayName, isOn: Binding(get: { selection == font }, set: { if $0 { onSelect(font) } }))
        }
    }
}
