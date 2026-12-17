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
                Group {
                    if container.isBootstrapped {
                        RootTabView()
                    } else if let bootstrapError = container.bootstrapError {
                        ContentUnavailableView {
                            Label("Setup Failed", systemImage: "exclamationmark.triangle.fill")
                        } description: {
                            Text(bootstrapError)
                        } actions: {
                            Button("Retry") {
                                Task { await container.bootstrap() }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    } else {
                        ProgressView("Preparing your gym…")
                    }
                }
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
