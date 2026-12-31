import MapKit
import SwiftUI

/// Lets something on a map be dragged to another spot.
struct MapDrag: ViewModifier {
    let spot: CLLocationCoordinate2D
    let map: MapProxy
    /// Set while the mouse is on it. The map itself has to hold still then, or it would move along.
    @Binding var isOver: Bool
    let drop: (CLLocationCoordinate2D) -> Void

    /// How far it has been dragged so far.
    @State private var drag = CGSize.zero

    func body(content: Content) -> some View {
        content
            .offset(drag)
            .onHover { if drag == .zero { isOver = $0 } }
            .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .global)
                .onChanged { drag = $0.translation }
                .onEnded { move in
                    // The spot moves as far as the mouse did.
                    if let start = map.convert(spot, to: .global),
                       let end = map.convert(CGPoint(x: start.x + move.translation.width, y: start.y + move.translation.height), from: .global) {
                        drop(end)
                    }
                    (drag, isOver) = (.zero, false)
                })
    }
}
