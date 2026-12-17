import SwiftUI
import TrainingCore

public struct RootTabView: View {
    @Environment(AppContainer.self) private var container
    @State private var isShowingSettings = false

    public init() {}

    public var body: some View {
        TabView {
            NavigationStack {
                TrainHomeView()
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
                ProgressDashboardView()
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
