import SwiftUI

/// One page on everything the app can do, in the order someone new would need it.
struct HelpView: View {
    static let window = "help"

    private struct Topic: Identifiable {
        let icon: String
        let title: String
        let steps: [String]
        var id: String { title }
    }

    private static let topics = [
        Topic(icon: "hand.tap.fill", title: "Mark a state you've been to", steps: [
            "Click the state on the US map to open it.",
            "Check everything you've done there. It saves right away.",
            "Click the arrow at the top left to go back. The state now has a color and an icon.",
            "Faster: on the US map, right-click a state and choose from the menu. On a trackpad, click with two fingers.",
        ]),
        Topic(icon: "mappin.circle.fill", title: "Add a place", steps: [
            "Open a state and click the spot on the map. You can also type a town, campground or address in the search box.",
            "Choose what you did there. A name, dates, notes and photos are up to you.",
            "Click Add Place.",
        ]),
        Topic(icon: "pencil.circle.fill", title: "Change, move or delete a place", steps: [
            "Open its state, then click its pin or its name in the list.",
            "To move it, drag the pin. Or click Move Pin, then click the right spot.",
            "Click Save when you're done, or Delete to remove the place.",
        ]),
        Topic(icon: "paintpalette.fill", title: "What the colors mean", steps: [
            "The list on the left shows what each color and icon stands for.",
            "If you've done several of these in a state, the map shows the one highest on the list.",
            "Drag a line up or down to change the order. Click its icon to pick another icon or color.",
            "Point at any state to see everything you've done there.",
        ]),
        Topic(icon: "arrow.uturn.backward.circle.fill", title: "Fix a mistake", steps: [
            "Choose Undo from the Edit menu, or press Command-Z. You can do it more than once.",
            "Undo works until you quit the app.",
        ]),
        Topic(icon: "externaldrive.fill", title: "Keep your map safe", steps: [
            "Your map is stored only on this Mac. Choose Back Up from the File menu now and then, and keep the file somewhere else, such as a USB drive.",
            "To get it back, choose Restore from Backup from the File menu.",
        ]),
        Topic(icon: "textformat.size", title: "Make it easier to read", steps: [
            "Choose Bigger Text from the View menu, or press Command and the plus key.",
            "Settings has light and dark colors, and a satellite view for the state maps.",
        ]),
    ]

    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                ForEach(Self.topics) { topic in
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: topic.icon)
                            .font(.system(size: 22 * textSize.scale))
                            .foregroundStyle(.tint)
                            .frame(width: 32 * textSize.scale)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(topic.title).text(.title).accessibilityAddTraits(.isHeader)
                            ForEach(topic.steps, id: \.self) { step in
                                Text(step).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
            .text(.body)
            .lineSpacing(2)
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minWidth: 420, idealWidth: 540 * textSize.scale, minHeight: 360, idealHeight: 640)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
