import SwiftUI

/// What Campadre is, which version this is, and where it comes from.
struct AboutView: View {
    static let window = "about"
    static let version = "Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")"
    private static let repository = URL(string: "https://github.com/bradpennsy/Campadre")!

    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard
    @State private var isShowingCredits = false

    var body: some View {
        VStack(spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            VStack(spacing: 4) {
                Text("Campadre")
                    .font(.system(size: 24 * textSize.scale, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(Self.version).note().textSelection(.enabled)
            }
            Text("Keep track of the states you've been to, and plan the next trip.")
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Link(destination: Self.repository) { ButtonText(title: "View on GitHub", systemImage: nil) }
                    .help(Self.repository.absoluteString)
                Button(sized: "Credits") { isShowingCredits = true }
            }
            .buttonStyle(.bordered)
            Text("© 2026 bradpennsy, MIT license").note()
        }
        .text(.body)
        .padding(.horizontal, 32)
        .padding(.vertical, 24)
        .frame(width: 320 + textSize.extraWidth)
        .sheet(isPresented: $isShowingCredits) { CreditsView() }
    }
}

/// The work of others that Campadre uses, with the licenses it comes under.
private struct CreditsView: View {
    private struct Credit: Identifiable {
        let id: String
        let use: String
        let link: URL
        /// The license's file, among the app's resources.
        let license: String

        var terms: String {
            Bundle.main.url(forResource: license, withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        }
    }

    private static let credits = [
        Credit(id: "us-atlas", use: "The state outlines, by Michael Bostock, based on US Census Bureau maps.",
               link: URL(string: "https://github.com/topojson/us-atlas")!, license: "us-atlas-LICENSE"),
        Credit(id: "Sparkle", use: "Finds and installs new versions of Campadre.",
               link: URL(string: "https://sparkle-project.org")!, license: "Sparkle-LICENSE"),
    ]

    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ForEach(Self.credits) { credit in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(credit.id).text(.title).accessibilityAddTraits(.isHeader)
                            Text(credit.use)
                            Link(credit.link.absoluteString, destination: credit.link)
                            Text(credit.terms).note().textSelection(.enabled).padding(.top, 6)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                Spacer()
                Button(sized: "Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .text(.body)
        .frame(width: 480 + textSize.extraWidth, height: 440)
    }
}
