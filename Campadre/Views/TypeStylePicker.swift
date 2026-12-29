import AppKit
import SwiftUI

/// Chooses a type's icon and color. Opens from the type's badge in the ranking.
struct TypeStylePicker: View {
    let typeID: UUID

    @Environment(TravelStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let type = store.data.type(typeID) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Icon").text(.heading)
                Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                    ForEach(Array(stride(from: 0, to: StayIcon.all.count, by: 7)), id: \.self) { start in
                        GridRow {
                            ForEach(StayIcon.all[start ..< min(start + 7, StayIcon.all.count)]) { icon in
                                IconChoice(icon: icon, type: type) { store.update("Change Icon") { $0.setIcon(icon.symbol, for: typeID) } }
                            }
                        }
                    }
                }

                Text("Color").text(.heading).padding(.top, 8)
                HStack(spacing: 0) {
                    ForEach(TravelData.palette, id: \.self) { hex in
                        ColorChoice(hex: hex, isSelected: hex == type.colorHex) { store.update("Change Color") { $0.setColor(hex, for: typeID) } }
                    }
                }
                Button("More Colors…") {
                    dismiss()
                    // The Colors window reports every movement of the mouse. Undo takes them back in one go.
                    let opening = UUID().uuidString
                    ColorPanel.shared.open(at: type.colorHex) { hex in store.update("Change Color", merging: opening) { $0.setColor(hex, for: typeID) } }
                }
                .padding(.top, 2)
            }
            .text(.body)
            .padding(16)
        }
    }
}

private struct IconChoice: View {
    let icon: StayIcon
    let type: StayType
    let choose: () -> Void

    @State private var hovering = false

    private var isSelected: Bool { icon.symbol == type.icon }

    var body: some View {
        Button(action: choose) {
            Group {
                if isSelected {
                    TypeBadge(type: type, size: 30)
                } else {
                    Image(systemName: icon.symbol).resizable().scaledToFit().frame(width: 18, height: 18)
                }
            }
            .frame(width: 34, height: 34)
            .background(.primary.opacity(hovering && !isSelected ? 0.1 : 0), in: .circle)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(icon.name)
        .accessibilityLabel(icon.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct ColorChoice: View {
    let hex: String
    let isSelected: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            Circle()
                .fill(Color(hex: hex))
                .frame(width: 22, height: 22)
                .overlay {
                    if isSelected { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.ink(on: hex)) }
                }
                .padding(3)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Color \((TravelData.palette.firstIndex(of: hex) ?? 0) + 1)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The Mac's Colors window. SwiftUI's own color button stops working once the popover it is in closes, which clicking that window does.
@MainActor
private final class ColorPanel: NSObject {
    static let shared = ColorPanel()

    private var picked: ((String) -> Void)?

    func open(at hex: String, picked: @escaping (String) -> Void) {
        let panel = NSColorPanel.shared
        // Setting the starting color must not count as picking one for whichever type was open before.
        self.picked = nil
        panel.showsAlpha = false
        panel.isContinuous = true
        panel.color = NSColor(Color(hex: hex))
        panel.setTarget(self)
        panel.setAction(#selector(changed))
        self.picked = picked
        panel.orderFront(nil)
    }

    @objc private func changed(_ panel: NSColorPanel) {
        if let hex = Color(nsColor: panel.color).hex { picked?(hex) }
    }
}
