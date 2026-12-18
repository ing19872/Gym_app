import SwiftUI

@main
struct GymApp: App {
    @State private var container: AppContainer?
    @State private var startupError: String?
    @State private var navigation = AppNavigationModel()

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
            Group {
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
                    .environment(navigation)
                    .preferredColorScheme(.dark)
                    .task {
                        await container.bootstrap()
                    }
                } else {
                    ContentUnavailableView(
                        "Database Unavailable",
                        systemImage: "exclamationmark.triangle.fill",
                        description: Text(startupError ?? "Unable to initialise local SQLite storage.")
                    )
                    .preferredColorScheme(.dark)
                }
            }
        }
        #if os(macOS)
        .defaultSize(width: 1120, height: 760)
        #endif
        .commands {
            AppCommands(navigation: navigation)
        }

        #if os(macOS)
        Settings {
            if let container {
                SettingsView()
                    .environment(container)
                    .preferredColorScheme(.dark)
                    .frame(minWidth: 460, minHeight: 420)
            }
        }
        #endif
    }
}

private struct AppCommands: Commands {
    let navigation: AppNavigationModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Freestyle Workout") {
                navigation.isShowingFreestyleWorkout = true
            }
            .keyboardShortcut("n", modifiers: .command)
        }

        CommandMenu("Navigate") {
            ForEach(AppDestination.allCases) { destination in
                Button(destination.title) {
                    navigation.selectedDestination = destination
                }
                .keyboardShortcut(destination.shortcutKey, modifiers: .command)
            }

            #if !os(macOS)
            Divider()

            Button("Settings") {
                navigation.isShowingSettings = true
            }
            .keyboardShortcut(",", modifiers: .command)
            #endif
        }
    }
}
