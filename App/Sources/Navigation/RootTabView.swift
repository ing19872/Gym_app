import SwiftUI
import TrainingCore

public struct RootTabView: View {
    @Environment(AppContainer.self) private var container
    @State private var isShowingSettings = false

    public init() {}

    public var body: some View {
        TabView {
            NavigationStack {
                ContentUnavailableView(
                    "Ready to Train",
                    systemImage: "figure.strengthtraining.traditional",
                    description: Text("Your active cycle run and workout logger will live here (Task 10).")
                )
                .navigationTitle("Train")
                .toolbar { settingsToolbarItem }
            }
            .tabItem {
                Label("Train", systemImage: "flame.fill")
            }

            NavigationStack {
                ProgramsListView()
                    .toolbar { settingsToolbarItem }
            }
            .tabItem {
                Label("Programmes", systemImage: "list.bullet.rectangle.portrait")
            }

            NavigationStack {
                ExerciseLibraryView()
                    .toolbar { settingsToolbarItem }
            }
            .tabItem {
                Label("Exercises", systemImage: "dumbbell.fill")
            }

            NavigationStack {
                ContentUnavailableView(
                    "Progress & Velocity",
                    systemImage: "chart.xyaxis.line",
                    description: Text("Cycle comparisons, e1RM, and velocity-at-load trends will live here (Task 11).")
                )
                .navigationTitle("Progress")
                .toolbar { settingsToolbarItem }
            }
            .tabItem {
                Label("Progress", systemImage: "chart.xyaxis.line")
            }
        }
        .sheet(isPresented: $isShowingSettings) {
            SettingsView()
        }
    }

    @ToolbarContentBuilder
    private var settingsToolbarItem: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                isShowingSettings = true
            } label: {
                Image(systemName: "gearshape")
            }
            .accessibilityLabel("Settings")
        }
    }
}
