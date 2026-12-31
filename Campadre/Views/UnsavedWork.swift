import Foundation

/// What would be lost by closing the window or quitting: a place, a new stop, or both. It says what to ask and what each answer does.
@MainActor
struct UnsavedWork {
    let pin: PinDraft
    let planner: TripPlanner

    struct Choice: Identifiable {
        let title: String
        var loses = false
        let action: @MainActor () -> Void
        var id: String { title }
    }

    var isEmpty: Bool { !pin.hasChanges && !planner.draftHasChanges }

    private var canSavePin: Bool { !pin.isMissingType }

    var question: String {
        guard planner.draftHasChanges else { return pin.question }
        guard pin.hasChanges else { return planner.canSaveDraft ? "Add this new stop to your trip?" : "Close without adding this new stop?" }
        return canSavePin || planner.canSaveDraft ? "Save your place and your new stop?" : "Close without saving your place and your new stop?"
    }

    var detail: String {
        guard planner.draftHasChanges else { return pin.questionDetail }
        guard pin.hasChanges else { return planner.unsavedDetail }
        return switch (canSavePin, planner.canSaveDraft) {
        case (true, true): "If you don't save, what you entered for both will be lost."
        case (true, false): "To save the stop too, first choose what you did there."
        case (false, true): "To save the place too, first choose what you did there."
        case (false, false): "To save them, first choose what you did at each one."
        }
    }

    /// Every answer but Cancel.
    var choices: [Choice] {
        let (pin, planner) = (pin, planner)
        guard pin.hasChanges else {
            return (planner.canSaveDraft ? [Choice(title: "Add Stop") { planner.saveDraft() }] : []) + [Choice(title: "Don't Add", loses: true) { planner.dropDraft() }]
        }
        guard planner.draftHasChanges else {
            return (canSavePin ? [Choice(title: "Save") { pin.save() }] : []) + [Choice(title: "Don't Save", loses: true) { pin.discard() }]
        }
        let save: Choice? = switch (canSavePin, planner.canSaveDraft) {
        case (true, true):
            Choice(title: "Save Both") {
                pin.save()
                planner.saveDraft()
            }
        case (true, false):
            Choice(title: "Save the Place Only") {
                pin.save()
                planner.dropDraft()
            }
        case (false, true):
            Choice(title: "Save the Stop Only") {
                pin.discard()
                planner.saveDraft()
            }
        case (false, false): nil
        }
        return [save].compactMap(\.self) + [Choice(title: "Don't Save", loses: true) {
            pin.discard()
            planner.dropDraft()
        }]
    }
}
