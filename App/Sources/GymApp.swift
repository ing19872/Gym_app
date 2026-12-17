import SwiftUI

@main
struct GymApp: App {
    @State private var container: AppContainer?
    @State private var startupError: String?

    init() {
        do {
            let live = try AppContainer.makeLive()
            _container = State(initialValue: live)
        } catch {
            _startupError = State(initialValue: error.localizedDescription)
        }
    }

    var body: some Scene {
        WindowGroup {
            if let container {
                RootTabView()
                    .environment(container)
                    .task {
                        await container.bootstrap()
                    }
            } else {
                ContentUnavailableView(
                    "Database Unavailable",
                    systemImage: "exclamationmark.triangle.fill",
                    description: Text(startupError ?? "Unable to initialise local SQLite storage.")
                )
            }
        }
    }
}
