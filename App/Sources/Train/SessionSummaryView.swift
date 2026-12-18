import SwiftUI
import TrainingCore

public struct ExerciseSummaryItem: Identifiable, Sendable {
    public let id: UUID
    public let name: String
    public let completedSets: Int
    public let highlightText: String
    public let bestVelocityMps: Double?

    public init(
        id: UUID,
        name: String,
        completedSets: Int,
        highlightText: String,
        bestVelocityMps: Double? = nil
    ) {
        self.id = id
        self.name = name
        self.completedSets = completedSets
        self.highlightText = highlightText
        self.bestVelocityMps = bestVelocityMps
    }
}

public struct SessionSummaryData: Identifiable, Sendable {
    public let id: UUID
    public let title: String
    public let completedAt: Date
    public let elapsedSeconds: Int
    public let completedSetCount: Int
    public let totalSetCount: Int
    public let totalVolumeDisplay: Double
    public let weightUnit: WeightUnit
    public let exerciseSummaries: [ExerciseSummaryItem]

    public init(
        id: UUID = UUID(),
        title: String,
        completedAt: Date,
        elapsedSeconds: Int,
        completedSetCount: Int,
        totalSetCount: Int,
        totalVolumeDisplay: Double,
        weightUnit: WeightUnit,
        exerciseSummaries: [ExerciseSummaryItem]
    ) {
        self.id = id
        self.title = title
        self.completedAt = completedAt
        self.elapsedSeconds = elapsedSeconds
        self.completedSetCount = completedSetCount
        self.totalSetCount = totalSetCount
        self.totalVolumeDisplay = totalVolumeDisplay
        self.weightUnit = weightUnit
        self.exerciseSummaries = exerciseSummaries
    }
}

public struct SessionSummaryView: View {
    public let summary: SessionSummaryData
    public let onDone: () -> Void

    public init(summary: SessionSummaryData, onDone: @escaping () -> Void) {
        self.summary = summary
        self.onDone = onDone
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    heroHeader
                    telemetryGrid
                    exerciseBreakdownCard
                }
                .frame(maxWidth: Theme.Layout.readableMaxWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.lg)
                .padding(.bottom, Theme.Spacing.xxl)
            }
            .background(Theme.Colors.surfaceBase)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                bottomDoneBar
            }
            .navigationTitle("Summary")
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Hero Header

    private var heroHeader: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack(spacing: Theme.Spacing.sm) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.title3)
                    .foregroundStyle(Theme.Colors.optimal)

                Text("SESSION COMPLETE")
                    .font(.caption.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.Colors.optimal)
            }

            Text(summary.title)
                .font(.title2.bold())
                .tracking(-0.3)
                .foregroundStyle(.primary)

            HStack(spacing: Theme.Spacing.sm) {
                Text(summary.completedAt.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)

                Text("·")
                    .foregroundStyle(.tertiary)

                Text(formatElapsed(summary.elapsedSeconds))
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Spacing.lg)
        .background(Theme.Colors.surfaceCard, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.card)
                .stroke(Theme.Colors.hairline, lineWidth: 0.5)
        )
    }

    // MARK: - 2x2 Micro-Telemetry Grid

    private var telemetryGrid: some View {
        let columns = [
            GridItem(.flexible(), spacing: Theme.Spacing.md),
            GridItem(.flexible(), spacing: Theme.Spacing.md)
        ]

        return LazyVGrid(columns: columns, spacing: Theme.Spacing.md) {
            summaryTile(
                title: "Sets Completed",
                systemImage: "checkmark.square.fill",
                tint: Theme.Colors.optimal,
                value: "\(summary.completedSetCount)/\(summary.totalSetCount)",
                pill: "sets"
            )

            summaryTile(
                title: "Total Volume",
                systemImage: "scalemass.fill",
                tint: Theme.Colors.accent,
                value: formattedVolume(summary.totalVolumeDisplay),
                pill: summary.weightUnit.rawValue
            )

            summaryTile(
                title: "Duration",
                systemImage: "clock.fill",
                tint: Theme.Colors.recovery,
                value: formatElapsed(summary.elapsedSeconds),
                pill: "elapsed"
            )

            summaryTile(
                title: "Exercises",
                systemImage: "dumbbell.fill",
                tint: Theme.Colors.moderate,
                value: "\(summary.exerciseSummaries.count)",
                pill: "logged"
            )
        }
    }

    private func summaryTile(
        title: String,
        systemImage: String,
        tint: Color,
        value: String,
        pill: String
    ) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack(spacing: Theme.Spacing.xs) {
                Image(systemName: systemImage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Text(value)
                .font(.title3.bold().monospacedDigit())
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(pill)
                .font(.caption2.monospacedDigit().weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, Theme.Spacing.sm)
                .padding(.vertical, 3)
                .background(Theme.Colors.surfaceElevated, in: Capsule())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Spacing.lg)
        .background(Theme.Colors.surfaceCard, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.card)
                .stroke(Theme.Colors.hairline, lineWidth: 0.5)
        )
        .accessibilityElement(children: .combine)
    }

    // MARK: - Exercise Breakdown

    private var exerciseBreakdownCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("EXERCISE BREAKDOWN")
                .font(.caption2.weight(.semibold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
                .padding(.horizontal, Theme.Spacing.xs)

            if summary.exerciseSummaries.isEmpty {
                ContentUnavailableView(
                    "No Completed Sets",
                    systemImage: "checklist",
                    description: Text("No sets were marked complete during this session.")
                )
                .padding(.vertical, Theme.Spacing.lg)
                .frame(maxWidth: .infinity)
                .background(Theme.Colors.surfaceCard, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(summary.exerciseSummaries.enumerated()), id: \.element.id) { index, item in
                        HStack(spacing: Theme.Spacing.md) {
                            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                                Text(item.name)
                                    .font(.headline)
                                    .foregroundStyle(.primary)

                                Text(item.highlightText)
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }

                            Spacer(minLength: Theme.Spacing.sm)

                            VStack(alignment: .trailing, spacing: Theme.Spacing.xs) {
                                Text("\(item.completedSets) sets")
                                    .font(.caption.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, Theme.Spacing.sm)
                                    .padding(.vertical, 3)
                                    .background(Theme.Colors.surfaceElevated, in: Capsule())

                                if let vel = item.bestVelocityMps {
                                    Text(String(format: "%.2f m/s", vel))
                                        .font(.caption.monospacedDigit().weight(.bold))
                                        .foregroundStyle(Theme.Colors.optimal)
                                }
                            }
                        }
                        .padding(.horizontal, Theme.Spacing.lg)
                        .padding(.vertical, Theme.Spacing.md)

                        if index < summary.exerciseSummaries.count - 1 {
                            Rectangle()
                                .fill(Theme.Colors.hairline)
                                .frame(height: 0.5)
                                .padding(.leading, Theme.Spacing.lg)
                        }
                    }
                }
                .background(Theme.Colors.surfaceCard, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.card)
                        .stroke(Theme.Colors.hairline, lineWidth: 0.5)
                )
            }
        }
    }

    // MARK: - Bottom Done Bar

    private var bottomDoneBar: some View {
        Button(action: onDone) {
            Text("Done")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: Theme.Layout.primaryCTAHeight)
                .background(Theme.Colors.accent, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
        }
        .buttonStyle(.plain)
        .frame(maxWidth: Theme.Layout.readableMaxWidth)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, Theme.Spacing.md)
        .background(Theme.Colors.surfaceCard)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Theme.Colors.hairline)
                .frame(height: 0.5)
        }
    }

    // MARK: - Formatting

    private func formatElapsed(_ totalSeconds: Int) -> String {
        let hrs = totalSeconds / 3600
        let mins = (totalSeconds % 3600) / 60
        let secs = totalSeconds % 60
        if hrs > 0 {
            return String(format: "%d:%02d:%02d", hrs, mins, secs)
        }
        return String(format: "%02d:%02d", mins, secs)
    }

    private func formattedVolume(_ value: Double) -> String {
        if value >= 10_000 {
            return String(format: "%.1fk", value / 1_000.0)
        }
        return value.formatted(.number.precision(.fractionLength(0)))
    }
}

#Preview("Dark Mode") {
    SessionSummaryView(
        summary: SessionSummaryData(
            title: "Week 1 · Day 1 — GPP",
            completedAt: Date(),
            elapsedSeconds: 3_140,
            completedSetCount: 16,
            totalSetCount: 18,
            totalVolumeDisplay: 8_420,
            weightUnit: .lb,
            exerciseSummaries: [
                ExerciseSummaryItem(
                    id: UUID(),
                    name: "Eccentric Goblet Squat",
                    completedSets: 4,
                    highlightText: "Top: 70 lb × 8",
                    bestVelocityMps: 0.74
                ),
                ExerciseSummaryItem(
                    id: UUID(),
                    name: "Machine Chest-Supported Row",
                    completedSets: 5,
                    highlightText: "Top: 140 lb × 6"
                ),
                ExerciseSummaryItem(
                    id: UUID(),
                    name: "ISO Tuck Front Lever",
                    completedSets: 4,
                    highlightText: "Best: 0:20"
                )
            ]
        ),
        onDone: {}
    )
}

#Preview("Large Dynamic Type — Dark Mode") {
    SessionSummaryView(
        summary: SessionSummaryData(
            title: "Week 1 · Day 1 — GPP",
            completedAt: Date(),
            elapsedSeconds: 2_580,
            completedSetCount: 12,
            totalSetCount: 12,
            totalVolumeDisplay: 5_240,
            weightUnit: .lb,
            exerciseSummaries: [
                ExerciseSummaryItem(
                    id: UUID(),
                    name: "Eccentric Goblet Squat",
                    completedSets: 4,
                    highlightText: "Top: 70 lb × 8"
                )
            ]
        ),
        onDone: {}
    )
    .dynamicTypeSize(.accessibility1)
}
