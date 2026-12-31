import SwiftUI

/// A date that may not be set. Its button opens a calendar, where the date can also be typed.
struct DayField: View {
    let title: String
    @Binding var day: CalendarDay?
    /// The day the calendar opens on when none is set.
    var start = CalendarDay.today
    /// The first day that can be chosen.
    var earliest: CalendarDay?
    /// The last day that can be chosen.
    var latest: CalendarDay?
    /// Whether it can go back to not being set.
    var canClear = true

    @State private var isOpen = false
    @State private var shown = Date.now

    var body: some View {
        Button {
            shown = (day ?? start).date
            isOpen = true
        } label: {
            Label {
                Text(day?.date.formatted(date: .abbreviated, time: .omitted) ?? "Choose…")
            } icon: {
                Image(systemName: "calendar")
            }
            .text(.body)
        }
        .accessibilityLabel("\(title): \(day?.date.formatted(date: .long, time: .omitted) ?? "not set")")
        .popover(isPresented: $isOpen, arrowEdge: .leading) { calendar }
    }

    private var calendar: some View {
        let dates = (earliest?.date ?? .distantPast) ... (latest?.date ?? .distantFuture)
        let picked = Binding(get: { shown }, set: {
            shown = $0
            day = CalendarDay($0)
        })
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title)
                DatePicker(title, selection: picked, in: dates, displayedComponents: .date)
                    .datePickerStyle(.field)
                    .labelsHidden()
            }
            DatePicker(title, selection: picked, in: dates, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
            HStack {
                if day != nil, canClear {
                    Button(sized: "Clear") {
                        day = nil
                        isOpen = false
                    }
                }
                Spacer()
                Button(sized: "Done") {
                    // The day it opened on counts too, even if it was never clicked.
                    day = CalendarDay(shown)
                    isOpen = false
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .text(.body)
        .padding(16)
        .fixedSize()
    }
}
