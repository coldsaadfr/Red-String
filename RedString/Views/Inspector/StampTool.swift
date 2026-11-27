import SwiftUI

/// One-click rubber stamps in red or blue ink, plus custom text.
struct StampTool: View {
    let ids: Set<UUID>
    let hasStamp: Bool
    let controller: BoardController

    @State private var ink: InkColor = .red
    @State private var customText = ""

    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        Section("Detective Stamp") {
            Picker("Ink", selection: $ink) {
                ForEach(InkColor.allCases) { color in
                    Text(color.displayName).tag(color)
                }
            }
            .pickerStyle(.segmented)

            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(Stamp.presets, id: \.self) { text in
                    Button {
                        controller.applyStamp(text: text, ink: ink, to: ids)
                    } label: {
                        StampView(stamp: Stamp(text: text, ink: ink, angle: 0), maxWidth: 120)
                            .scaleEffect(0.75)
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color(red: 0.97, green: 0.95, blue: 0.88))
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Stamp “\(text)”")
                }
            }

            HStack {
                TextField("Custom stamp", text: $customText)
                    .onSubmit(applyCustom)
                Button("Stamp", action: applyCustom)
                    .disabled(customText.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            if hasStamp {
                Button("Remove Stamp", role: .destructive) {
                    controller.removeStamp(from: ids)
                }
            }
        }
    }

    private func applyCustom() {
        controller.applyStamp(text: customText, ink: ink, to: ids)
        customText = ""
    }
}
