import Foundation
import Observation

/// The pin being added or edited. Nothing reaches the map until it is saved.
@MainActor @Observable
final class PinDraft {
    var place: Place? { didSet { remember(oldValue) } }
    /// Whether the pin is being added, rather than already on the map.
    private(set) var isNew = false
    /// Marks one opening of a pin, so a picture that arrives late can't land in a later one.
    private(set) var session = UUID()
    /// How many batches of pictures are still being copied, for each session.
    var copying: [UUID: Int] = [:]

    /// The pin as it was opened, to tell whether anything has changed.
    @ObservationIgnored private var original: Place?
    /// Pictures copied in while it is open. Any it isn't saved with are erased once it closes.
    @ObservationIgnored private var incoming: [String] = []
    @ObservationIgnored private let store: TravelStore
    /// Off while the pin follows a change made elsewhere, which isn't something to undo here.
    @ObservationIgnored private var isRemembering = true

    init(store: TravelStore) { self.store = store }

    var isCopyingPhotos: Bool { copying[session, default: 0] > 0 }

    /// Whether it still has to be said what was done here. It can't be saved until then.
    var isMissingType: Bool { place?.typeID == Place.noType }

    /// Whether closing now would lose something worth asking about. Where a new pin sits isn't: one click puts it back.
    var hasChanges: Bool {
        guard let place, var original else { return false }
        if isNew { (original.latitude, original.longitude, original.stateCode) = (place.latitude, place.longitude, place.stateCode) }
        return isCopyingPhotos || place != original
    }

    /// What to ask before closing it with changes.
    var question: String {
        let name = place?.name ?? ""
        if isMissingType { return "Close without saving this new place?" }
        return isNew ? "Save this new place?" : name.isEmpty ? "Save your changes to this place?" : "Save your changes to “\(name)”?"
    }

    var questionDetail: String {
        (isMissingType ? "To save it, first choose what you did here." : "If you don't save, your changes will be lost.") + (isCopyingPhotos ? " Photos that are still being copied won't be included." : "")
    }

    // MARK: Opening

    func edit(_ saved: Place) { open(saved, isNew: false) }

    func add(_ new: Place) { open(new, isNew: true) }

    private func open(_ pin: Place, isNew: Bool) {
        discard()
        (place, original, self.isNew, session) = (pin, pin, isNew, UUID())
    }

    // MARK: Changing

    /// Moves the pin. A name that comes with the spot replaces one that came the same way, but not one that was typed.
    func move(latitude: Double, longitude: Double, state: String, name: String? = nil) {
        guard var moved = place else { return }
        (moved.latitude, moved.longitude, moved.stateCode) = (latitude, longitude, state)
        if let name, moved.name == original?.name {
            moved.name = name
            original?.name = name
        }
        place = moved
    }

    /// Adds a picture to the opening it was chosen in, unless that has since closed.
    func attach(_ photo: String, to session: UUID) {
        guard place != nil, session == self.session else { return store.removeUnused([photo]) }
        place?.photos.append(photo)
        incoming.append(photo)
    }

    /// Catches up after the map changed elsewhere, as when a type is deleted or the map is cleared or restored.
    func mapChanged() {
        guard var pin = place, var start = original else { return }
        if !isNew {
            // Saving a pin that was cleared would bring it back, and one that was restored would lose the restored version.
            guard var saved = store.data.places.first(where: { $0.id == pin.id }) else { return discard() }
            // A new type, or dates that a trip gave it, can go in without losing what's being typed.
            let now = saved
            (saved.typeID, saved.arrival, saved.departure) = (start.typeID, start.arrival, start.departure)
            guard saved == start else { return discard() }
            if pin.typeID == start.typeID { pin.typeID = now.typeID }
            Self.updateDates(of: &pin, from: start, to: now)
            start = now
        }
        let types = store.data.types
        // A new pin whose type is gone goes back to having none chosen.
        let fallback = isNew ? Place.noType : types[0].id
        if !types.contains(where: { $0.id == start.typeID }) { start.typeID = fallback }
        if !types.contains(where: { $0.id == pin.typeID }) { pin.typeID = fallback }
        original = start
        guard pin != place else { return }
        isRemembering = false
        place = pin
        isRemembering = true
    }

    /// Takes over days that changed on the map, except those changed here by hand.
    private static func updateDates(of pin: inout Place, from start: Place, to now: Place) {
        if pin.arrival == start.arrival { pin.arrival = now.arrival }
        if pin.departure == start.departure { pin.departure = now.departure }
        if let arrival = pin.arrival, let departure = pin.departure, departure < arrival { pin.departure = nil }
    }

    // MARK: Undoing

    private func remember(_ before: Place?) {
        guard isRemembering, let before, let place, before != place else { return }
        let (name, key) = Self.describe(before, place)
        record(name, before, merging: key)
    }

    private func record(_ name: String, _ before: Place, merging key: String? = nil) {
        let session = session
        store.history.record(name, owner: session, merging: key) { [weak self] in self?.putBack(before, name, in: session) ?? false }
    }

    private func putBack(_ earlier: Place, _ name: String, in session: UUID) -> Bool {
        guard let now = place, session == self.session else { return false }
        var earlier = earlier
        // Its type may have been deleted since.
        if earlier.typeID != Place.noType, store.data.type(earlier.typeID) == nil { earlier.typeID = now.typeID }
        guard earlier != now else { return false }
        record(name, now)
        isRemembering = false
        place = earlier
        isRemembering = true
        return true
    }

    /// Names a change for the Edit menu. Those with a key are undone together when they come in a row.
    private static func describe(_ old: Place, _ new: Place) -> (name: String, key: String?) {
        if (old.latitude, old.longitude) != (new.latitude, new.longitude) { return ("Move Pin", nil) }
        if old.typeID != new.typeID { return ("Change Visit Type", nil) }
        if old.photos != new.photos { return new.photos.count > old.photos.count ? ("Add Photos", "photos") : ("Remove Photo", nil) }
        if (old.arrival, old.departure) != (new.arrival, new.departure) { return ("Change Dates", "dates") }
        return ("Typing", old.name != new.name ? "name" : "notes")
    }

    // MARK: Closing

    /// Puts the pin on the map and closes it. Returns it as saved, or nil if it has no type yet or was cleared from the map meanwhile.
    @discardableResult
    func save() -> Place? {
        mapChanged()
        guard let place, !isMissingType else { return nil }
        store.update(isNew ? "Add Place" : "Edit Place") { $0.save(place) }
        discard()
        return place
    }

    func delete() {
        guard let place else { return }
        store.update("Delete Place") { $0.removePlace(place.id) }
        discard()
    }

    /// Closes the pin without saving it.
    func discard() {
        if place != nil { place = nil }
        original = nil
        store.history.forget(session)
        store.removeUnused(incoming)
        incoming = []
    }
}
