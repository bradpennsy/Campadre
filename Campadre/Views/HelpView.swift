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
        Topic(icon: "calendar", title: "Plan a trip", steps: [
            "Click Trips at the top left, then New Trip. Give it a start date and a rough end date.",
            "Set your home address in Settings, and trips start from there. To start one somewhere else, click Change beside Home at the top of its list.",
            "Click Add a Stop, then click the map or search for a place. Choose how many nights you want there, or the day you're leaving.",
            "A new stop goes at the end, or after the stop that's open. To put it somewhere else, choose another stop under “Comes after”.",
            "Campadre works out the dates and the drives, and shows how many nights are still free.",
            "Click a stop to change it. To move it on the map, drag its icon, or click Move on Map and then the right spot.",
            "Drag a stop up or down in the list to change the order. The ••• button beside it has more choices.",
            "If a stay is booked, check “It's booked”. Its date then stays put when the rest of the trip changes.",
            "Free nights and long drives have an Add a Stop button too, to find somewhere to stay in between.",
        ]),
        Topic(icon: "car.fill", title: "On the road", steps: [
            "When a stop's day comes, Campadre asks if you made it. Choose Yes and it goes on your map as visited.",
            "Staying longer? Click the stop and use the plus button. The stops after it move, except booked ones.",
            "Arrived early? Click the stop, then I'm Here Now.",
            "Stops you skip go to Maybe, so you can add them again later.",
            "Stayed somewhere that wasn't in the plan? Click Add a Stop beside the nights with no stop. If it's already a pin on your map, just click Add.",
            "You can change your plan without internet. New drive times fill in once you're back online.",
        ]),
        Topic(icon: "keyboard.fill", title: "Use the keyboard", steps: [
            "On the US map, the arrow keys go from state to state, and Return opens one.",
            "In a trip, the up and down arrows go from stop to stop, and Delete removes the one that's open.",
            "The menus at the top of the screen show more shortcuts, such as Command-N for a new trip.",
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
            "Settings has light and dark colors, and a satellite view for the maps.",
        ]),
        Topic(icon: "arrow.down.circle.fill", title: "Get new versions", steps: [
            "Campadre looks for a new version once a day and installs it when you quit. Your map and trips stay as they are.",
            "To look now, choose Check for Updates from the Campadre menu.",
            "To be in charge of it yourself, turn off Update automatically in Settings.",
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
