import SwiftUI

/// A message at the top of a map, with room for a button or two.
struct MapBanner<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 12) { content }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(.regularMaterial, in: .rect(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).stroke(.separator) }
            .shadow(color: .black.opacity(0.2), radius: 8, y: 3)
            .padding(12)
    }
}
