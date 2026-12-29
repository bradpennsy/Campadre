import Foundation
import Observation

/// Changes that can be taken back and put back again. The map and an open pin share one, so Undo always reverses the latest change.
@MainActor @Observable
final class UndoHistory {
    struct Step: Identifiable {
        let id = UUID()
        /// What was done, to follow "Undo" in the menu.
        let name: String
        let date = Date.now
        fileprivate let owner: UUID?
        fileprivate let key: String?
        /// Puts things back and records how to reverse that. Returns false if there was nothing left to put back.
        fileprivate let restore: @MainActor () -> Bool
    }

    private(set) var undos: [Step] = []
    private(set) var redos: [Step] = []

    @ObservationIgnored private var direction = Direction.forward
    private enum Direction { case forward, undoing, redoing }

    private static let limit = 100

    /// Remembers how to reverse a change that was just made. Changes in a row with the same key count as one.
    func record(_ name: String, owner: UUID? = nil, merging key: String? = nil, restore: @escaping @MainActor () -> Bool) {
        switch direction {
        case .undoing:
            redos.append(Step(name: name, owner: owner, key: nil, restore: restore))
        case .redoing:
            undos.append(Step(name: name, owner: owner, key: nil, restore: restore))
        case .forward:
            redos = []
            if let last = undos.last, let key, last.key == key, last.owner == owner { return }
            undos.append(Step(name: name, owner: owner, key: key, restore: restore))
            if undos.count > Self.limit { undos.removeFirst() }
        }
    }

    func undo() {
        direction = .undoing
        defer { direction = .forward }
        while let step = undos.popLast(), !step.restore() {}
    }

    func redo() {
        direction = .redoing
        defer { direction = .forward }
        while let step = redos.popLast(), !step.restore() {}
    }

    /// Drops the steps of something that has closed.
    func forget(_ owner: UUID) {
        guard undos.contains(where: { $0.owner == owner }) || redos.contains(where: { $0.owner == owner }) else { return }
        undos.removeAll { $0.owner == owner }
        redos.removeAll { $0.owner == owner }
    }

    func clear() {
        undos = []
        redos = []
    }
}
