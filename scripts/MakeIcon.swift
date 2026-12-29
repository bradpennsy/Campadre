// Draws the app icon from the real state shapes. Usage: scripts/make-icon.sh
import AppKit
import SwiftUI

private struct IconView: View {
    private let colors = ["C2410C", "0F9D8A", "2F66C8", "C58F1C"]
    /// Hand-picked so no two neighbors match among the big western states.
    private let picks: [String: Int] = [
        "WA": 2, "OR": 1, "CA": 3, "NV": 0, "ID": 3, "UT": 1, "AZ": 2, "MT": 1, "WY": 0, "CO": 3, "NM": 0,
        "ND": 2, "SD": 3, "NE": 1, "KS": 2, "OK": 1, "TX": 3, "MN": 0, "IA": 2, "MO": 0, "AR": 2, "LA": 1,
        "WI": 1, "IL": 3, "MS": 0, "MI": 2, "IN": 1, "OH": 0, "KY": 2, "TN": 3, "AL": 2, "GA": 1, "FL": 0,
        "SC": 3, "NC": 0, "VA": 1, "WV": 3, "PA": 2, "MD": 0, "DE": 1, "NJ": 3, "NY": 1, "CT": 0, "RI": 1, "MA": 2, "VT": 3,
        "NH": 0, "ME": 1, "DC": 2,
    ]

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 185, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: [Color(hex: "FBF6EA"), Color(hex: "E9DFC8")], startPoint: .top, endPoint: .bottom))
            Canvas { context, size in
                let states = StateAtlas.shared.states.filter { picks[$0.code] != nil }
                let box = states.map(\.mapPath.boundingRect).reduce(CGRect.null) { $0.union($1) }
                let scale = size.width * 0.86 / box.width
                let t = CGAffineTransform(translationX: size.width / 2, y: size.height * 0.56)
                    .scaledBy(x: scale, y: scale).translatedBy(x: -box.midX, y: -box.midY)
                for state in states {
                    let path = state.mapPath.applying(t)
                    context.fill(path, with: .color(Color(hex: colors[picks[state.code]!])))
                    context.stroke(path, with: .color(Color(hex: "FBF6EA")), lineWidth: 3)
                }
            }
            Pin().fill(Color(hex: "1F2937"))
                .overlay { Circle().fill(.white).frame(width: 92).offset(y: -52) }
                .frame(width: 236, height: 330)
                .shadow(color: .black.opacity(0.35), radius: 14, y: 10)
                .offset(x: 10, y: -110)
        }
        .frame(width: 824, height: 824)
        .clipShape(shape)
        .shadow(color: .black.opacity(0.25), radius: 12, y: 8)
        .frame(width: 1024, height: 1024)
    }
}

private struct Pin: Shape {
    func path(in rect: CGRect) -> Path {
        let r = rect.width / 2, center = CGPoint(x: rect.midX, y: rect.minY + r)
        return Path { p in
            p.addArc(center: center, radius: r, startAngle: .degrees(150), endAngle: .degrees(30), clockwise: false)
            p.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.maxY), control: CGPoint(x: rect.midX + r * 0.35, y: rect.minY + r * 2.2))
            p.addQuadCurve(to: CGPoint(x: center.x - r * cos(.pi / 6), y: center.y + r * 0.5),
                           control: CGPoint(x: rect.midX - r * 0.35, y: rect.minY + r * 2.2))
        }
    }
}

@main
struct MakeIcon {
    @MainActor static func main() throws {
        let renderer = ImageRenderer(content: IconView())
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { fatalError("Couldn't draw the icon") }
        try png.write(to: URL(filePath: CommandLine.arguments[1]))
    }
}
