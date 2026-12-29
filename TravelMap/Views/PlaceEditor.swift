import SwiftUI

/// Details for one pin, new or existing.
struct PlaceEditor: View {
    @Binding var place: Place
    /// Whether the next click on the map moves the pin.
    @Binding var isMoving: Bool
    let viewing: USState
    let save: () -> Void
    let cancel: () -> Void
    let delete: () -> Void

    @Environment(TravelStore.self) private var store
    @Environment(PinDraft.self) private var pin
    @State private var confirmingDelete = false
    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard

    private var otherState: USState? {
        place.stateCode == viewing.code ? nil : StateAtlas.shared[place.stateCode]
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(pin.isNew ? "Add a place" : "Edit place").text(.heading)
                        if pin.isNew {
                            Text("Not the right spot? Click the map again, or drag the pin.")
                                .note()
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            Button(sized: "Move Pin", systemImage: "mappin.and.ellipse") { isMoving = true }
                                .disabled(isMoving)
                                .help("Then click the right spot. You can also drag the pin.")
                                .padding(.top, 2)
                        }
                        if let otherState {
                            Label("This spot is in \(otherState.name), so it will be saved there.", systemImage: "info.circle")
                                .text(.note)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    field("What did you do here?") {
                        Picker("What did you do here?", selection: type) {
                            ForEach(store.data.types) { type in
                                HStack(spacing: 7) {
                                    TypeBadge(type: type, size: 18 * textSize.scale)
                                    Text(type.name)
                                }
                                .tag(UUID?.some(type.id))
                            }
                        }
                        .pickerStyle(.radioGroup)
                        .labelsHidden()
                    }

                    field("Name") {
                        TextField("Name", text: $place.name, prompt: Text("Optional")).labelsHidden()
                    }

                    field("Dates") {
                        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                            GridRow {
                                Text("Arrived")
                                DayField(title: "Arrived", day: arrival)
                            }
                            if let arrived = place.arrival {
                                GridRow {
                                    Text("Left")
                                    DayField(title: "Left", day: $place.departure, start: arrived, earliest: arrived)
                                }
                            }
                        }
                    }

                    field("Notes") {
                        TextEditor(text: $place.notes)
                            .text(.body)
                            .frame(height: 110)
                            .padding(4)
                            .scrollContentBackground(.hidden)
                            .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 6))
                            .overlay { RoundedRectangle(cornerRadius: 6).stroke(.separator) }
                            .accessibilityLabel("Notes")
                    }

                    field("Photos") {
                        photoSection
                    }

                    field("Street view") {
                        StreetView(latitude: place.latitude, longitude: place.longitude)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()
            if pin.isMissingType {
                Text("Choose what you did here, then click Add Place.")
                    .text(.note)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding([.horizontal, .top], 12)
            }
            HStack {
                if !pin.isNew {
                    Button(sized: "Delete…", role: .destructive) { confirmingDelete = true }
                }
                Spacer()
                // While a pin is being moved, Escape stops that first.
                Button(sized: "Cancel", action: cancel).keyboardShortcut(isMoving ? nil : .cancelAction)
                Button(sized: pin.isNew ? "Add Place" : "Save", action: save).keyboardShortcut(.defaultAction)
                    // Saving now would leave out the ones still being copied.
                    .disabled(pin.isCopyingPhotos || pin.isMissingType)
            }
            .padding(12)
        }
        .confirmationDialog("Delete this place?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive, action: delete)
        } message: {
            Text("The pin, its notes and its photos will be removed. You can bring them back with Undo until you quit Travel Map.")
        }
    }

    private var photoSection: some View {
        // A picture still on its way belongs to the opening it was added in, even if this pin has closed by then.
        let session = pin.session
        return PhotoSection(names: place.photos, photos: store.photos, attach: { [pin] in pin.attach($0, to: session) },
                            remove: { name in place.photos.removeAll { $0 == name } },
                            adding: Binding(get: { [pin] in pin.copying[session, default: 0] }, set: { [pin] in pin.copying[session] = $0 == 0 ? nil : $0 }))
            .id(session)
    }

    /// Nothing is picked until the place has a type.
    private var type: Binding<UUID?> {
        Binding(get: { place.typeID == Place.noType ? nil : place.typeID }, set: { if let new = $0 { place.typeID = new } })
    }

    /// Leaving can't come before arriving, so a day that no longer fits is taken out.
    private var arrival: Binding<CalendarDay?> {
        Binding(get: { place.arrival }, set: { new in
            place.arrival = new
            if let left = place.departure, new.map({ left < $0 }) ?? true { place.departure = nil }
        })
    }

    private func field(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).note()
            content()
        }
    }
}
