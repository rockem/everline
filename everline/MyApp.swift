import SwiftUI

/// The app entry point: builds the calendar, clock, model and notebook, shows the one window with `ContentView`, and on
/// iOS reports the scene leaving and returning to the notebook (macOS reports that itself).
@main struct MyApp: App {
    private let notebook: Notebook
    private let model: NoteRangeModel

    init() {
        Fonts.register()
        let calendar = DayCalendar.makeDefault()
        let clock = calendar.makeClock()
        model = NoteRangeModel(today: clock(), calendar: calendar)
        notebook = Notebook.makeDefault(model: model, clock: clock)
    }
    #if !os(macOS)
        @Environment(\.scenePhase) private var scenePhase
    #endif

    var body: some Scene {
        #if os(macOS)
            Window("Everline", id: "main") {
                ContentView(model: model)
            }
            .windowStyle(.hiddenTitleBar)
        #else
            WindowGroup {
                ContentView(model: model)
                    .onChange(of: scenePhase) { _, phase in
                        if phase == .active { notebook.returning() } else { notebook.leaving() }
                    }
            }
        #endif
    }
}
