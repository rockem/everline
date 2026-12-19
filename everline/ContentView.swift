import SwiftUI

/// The page: the week strip above one centered column with the selected day's title and its note editor. It lays the
/// pieces out and connects the editor to the model's text; what happens to the text is the model's business.
struct ContentView: View {
    @State private var model: NoteRangeModel

    init(model: NoteRangeModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        VStack(spacing: 0) {
            WeekStrip(model: model)
                .padding(.top, Self.windowButtonsBand)
            VStack(alignment: .leading, spacing: 32) {
                PageHeader(day: model.selected, calendar: model.calendar)
                // A fresh editor per day gives each day its own undo history and takes focus on creation.
                NoteEditor(text: Binding(get: { model.text }, set: { model.text = $0 }))
                    .id(model.selected)
            }
            .frame(maxWidth: 680)
            .padding(.horizontal, 24)
            .padding(.vertical, Self.columnMargin)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.background)
        #if os(macOS)
            // The title bar is hidden (see `MyApp`), so the content reaches the top edge; the band above the strip
            // keeps the window buttons clear of it.
            .ignoresSafeArea(.container, edges: .top)
        #endif
    }

    /// The room above the page header and below the note, so the column has the same spacing top and bottom.
    private static let columnMargin: CGFloat = 56

    /// The height of the title bar the window no longer has: room for the traffic-light buttons on macOS.
    private static let windowButtonsBand: CGFloat = {
        #if os(macOS)
            28
        #else
            0
        #endif
    }()
}

#Preview {
    ContentView(model: NoteRangeModel(today: Day(2026, 10, 28), calendar: DayCalendar(.current)))
}
