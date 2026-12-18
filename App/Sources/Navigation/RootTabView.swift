import SwiftUI
import TrainingCore

public enum AppDestination: String, CaseIterable, Identifiable, Hashable, Sendable {
    case train
    case programs
    case exercises
    case history

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .train: "Today"
        case .programs: "Programmes"
        case .exercises: "Exercises"
        case .history: "History"
        }
    }

    public var systemImage: String {
        switch self {
        case .train: "flame.fill"
        case .programs: "list.bullet.rectangle.portrait"
        case .exercises: "dumbbell.fill"
        case .history: "chart.xyaxis.line"
        }
    }

    public var shortcutKey: KeyEquivalent {
        switch self {
        case .train: KeyEquivalent("1")
        case .programs: KeyEquivalent("2")
        case .exercises: KeyEquivalent("3")
        case .history: KeyEquivalent("4")
        }
    }

    public var accentTheme: Theme.TabAccentTheme {
        switch self {
        case .train: Theme.TabAccent.today
        case .programs: Theme.TabAccent.programmes
        case .exercises: Theme.TabAccent.exercises
        case .history: Theme.TabAccent.history
        }
    }
}

@MainActor
@Observable
public final class AppNavigationModel {
    public var selectedDestination: AppDestination = .train
    public var columnVisibility: NavigationSplitViewVisibility = .automatic
    public var isShowingSettings: Bool = false
    public var isShowingFreestyleWorkout: Bool = false
    public var isBottomBarCollapsed: Bool = false
    public var pushedDetailDepth: Int = 0

    public var shouldShowBottomBar: Bool {
        pushedDetailDepth == 0 && !isShowingSettings && !isShowingFreestyleWorkout
    }

    public init() {}
}

private struct FloatingTabBarVisibilityModifier: ViewModifier {
    @Environment(AppNavigationModel.self) private var navigation: AppNavigationModel?

    func body(content: Content) -> some View {
        content
            .onAppear {
                navigation?.pushedDetailDepth += 1
            }
            .onDisappear {
                if let navigation {
                    navigation.pushedDetailDepth = max(0, navigation.pushedDetailDepth - 1)
                }
            }
    }
}

public extension View {
    func hidesFloatingTabBar() -> some View {
        modifier(FloatingTabBarVisibilityModifier())
    }
}

public struct RootTabView: View {
    @Environment(AppContainer.self) private var container
    @Environment(AppNavigationModel.self) private var navigation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tabIndicatorNamespace

    public init() {}

    public var body: some View {
        @Bindable var nav = navigation

        #if os(macOS)
        splitViewShell(nav: $nav)
            .sheet(isPresented: $nav.isShowingFreestyleWorkout) {
                ActiveWorkoutView(sessionTemplate: nil, cycleRun: nil)
                    .frame(minWidth: 680, minHeight: 560)
            }
        #else
        floatingCapsuleShell(nav: $nav)
            .sheet(isPresented: $nav.isShowingSettings) {
                SettingsView()
            }
            .fullScreenCover(isPresented: $nav.isShowingFreestyleWorkout) {
                ActiveWorkoutView(sessionTemplate: nil, cycleRun: nil)
            }
        #endif
    }

    // MARK: - Split View Shell (macOS)

    #if os(macOS)
    private var splitSelectionBinding: Binding<AppDestination?> {
        Binding(
            get: { navigation.selectedDestination },
            set: { newValue in
                if let newValue {
                    navigation.selectedDestination = newValue
                }
            }
        )
    }

    private func splitViewShell(nav: Bindable<AppNavigationModel>) -> some View {
        NavigationSplitView(columnVisibility: nav.columnVisibility) {
            List(selection: splitSelectionBinding) {
                ForEach(AppDestination.allCases) { destination in
                    Label(destination.title, systemImage: destination.systemImage)
                        .tag(destination)
                        .frame(minHeight: Theme.Layout.minTapTarget)
                }
            }
            .navigationTitle("GymApp")
            .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 280)
        } detail: {
            NavigationStack {
                destinationView(for: navigation.selectedDestination)
                    .toolbar { splitViewToolbarItems }
            }
        }
    }

    @ToolbarContentBuilder
    private var splitViewToolbarItems: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                navigation.isShowingFreestyleWorkout = true
            } label: {
                Label("New Workout", systemImage: "plus")
                    .frame(minWidth: Theme.Layout.minTapTarget, minHeight: Theme.Layout.minTapTarget)
            }
            .keyboardShortcut("n", modifiers: .command)
            .accessibilityLabel("New Freestyle Workout")
        }
    }
    #endif

    // MARK: - Floating Capsule Shell (iPhone & iPadOS)

    #if !os(macOS)
    private func floatingCapsuleShell(nav: Bindable<AppNavigationModel>) -> some View {
        NavigationStack {
            destinationView(for: navigation.selectedDestination)
                .toolbar { iosToolbarItems }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 14)
                        .onChanged { value in
                            if value.translation.height < -24 && !navigation.isBottomBarCollapsed {
                                setBottomBarCollapsed(true)
                            } else if value.translation.height > 20 && navigation.isBottomBarCollapsed {
                                setBottomBarCollapsed(false)
                            }
                        }
                )
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if navigation.shouldShowBottomBar {
                floatingTabCapsule
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private var floatingTabCapsule: some View {
        let isCollapsed = navigation.isBottomBarCollapsed
        let selectedAccent = navigation.selectedDestination.accentTheme

        return HStack(spacing: isCollapsed ? Theme.Spacing.xs : Theme.Spacing.xs + 2) {
            ForEach(AppDestination.allCases) { destination in
                let isSelected = navigation.selectedDestination == destination

                Button {
                    if reduceMotion {
                        navigation.selectedDestination = destination
                        navigation.isBottomBarCollapsed = false
                    } else {
                        withAnimation(.snappy(duration: 0.28)) {
                            navigation.selectedDestination = destination
                            navigation.isBottomBarCollapsed = false
                        }
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: destination.systemImage)
                            .font(isCollapsed ? .body.weight(.semibold) : .subheadline.weight(.semibold))

                        if !isCollapsed {
                            Text(destination.title)
                                .font(.caption2.weight(isSelected ? .bold : .medium))
                                .lineLimit(1)
                        }
                    }
                    .foregroundStyle(isSelected ? selectedAccent.primary : Color.white.opacity(0.55))
                    .frame(maxWidth: .infinity, minHeight: isCollapsed ? Theme.Layout.minTapTarget : 52)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(selectedAccent.tint)
                                .overlay(
                                    Capsule()
                                        .stroke(selectedAccent.primary.opacity(0.45), lineWidth: 0.75)
                                )
                                .matchedGeometryEffect(id: "activeTabThumb", in: tabIndicatorNamespace)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(destination.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(Theme.Spacing.xs + 2)
        .frame(maxWidth: isCollapsed ? 280 : 440)
        .background(.ultraThinMaterial, in: Capsule())
        .background(Theme.Colors.surfaceCard.opacity(0.88), in: Capsule())
        .overlay(
            Capsule()
                .stroke(
                    LinearGradient(
                        colors: [selectedAccent.primary.opacity(0.30), Color.white.opacity(0.06)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.85
                )
        )
        .shadow(color: selectedAccent.primary.opacity(0.22), radius: 14, y: 4)
        .shadow(color: .black.opacity(0.50), radius: 16, y: 6)
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.bottom, isCollapsed ? 2 : Theme.Spacing.sm)
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: navigation.selectedDestination)
        .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: isCollapsed)
    }

    private func setBottomBarCollapsed(_ collapsed: Bool) {
        if reduceMotion {
            navigation.isBottomBarCollapsed = collapsed
        } else {
            withAnimation(.snappy(duration: 0.28)) {
                navigation.isBottomBarCollapsed = collapsed
            }
        }
    }

    @ToolbarContentBuilder
    private var iosToolbarItems: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                navigation.isShowingSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .frame(minWidth: Theme.Layout.minTapTarget, minHeight: Theme.Layout.minTapTarget)
            }
            .accessibilityLabel("Settings")
        }
    }
    #endif

    // MARK: - Destination Routing

    @ViewBuilder
    private func destinationView(for destination: AppDestination) -> some View {
        switch destination {
        case .train:
            TrainHomeView()
        case .programs:
            ProgramsListView()
        case .exercises:
            ExerciseLibraryView()
        case .history:
            ProgressDashboardView()
        }
    }
}

// MARK: - Previews

@MainActor
private func makeRootPreviewContainer() -> AppContainer {
    let container = try! AppContainer.makeInMemory()
    Task {
        await container.bootstrap()
    }
    return container
}

#Preview("iOS Compact — Dark Mode") {
    RootTabView()
        .environment(makeRootPreviewContainer())
        .environment(AppNavigationModel())
        .environment(\.horizontalSizeClass, .compact)
        .preferredColorScheme(.dark)
}

#Preview("iPad Regular — Floating Bar") {
    RootTabView()
        .environment(makeRootPreviewContainer())
        .environment(AppNavigationModel())
        .environment(\.horizontalSizeClass, .regular)
        .preferredColorScheme(.dark)
}

#Preview("Collapsed Floating Bar") {
    let nav = AppNavigationModel()
    nav.isBottomBarCollapsed = true
    return RootTabView()
        .environment(makeRootPreviewContainer())
        .environment(nav)
        .environment(\.horizontalSizeClass, .compact)
        .preferredColorScheme(.dark)
}

#Preview("Large Dynamic Type") {
    RootTabView()
        .environment(makeRootPreviewContainer())
        .environment(AppNavigationModel())
        .environment(\.horizontalSizeClass, .compact)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility1)
}
