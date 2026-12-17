import SwiftUI
import TrainingCore

public struct CycleRunSummaryView: View {
    let summary: CycleSummaryDTO

    public init(summary: CycleSummaryDTO) {
        self.summary = summary
    }

    public var body: some View {
        List {
            Section("Overview") {
                LabeledContent("Cycle", value: summary.cycleName)
                LabeledContent("Run Number", value: "Run #\(summary.runNumber)")
                LabeledContent("Sessions Completed", value: "\(summary.completedSessions) / \(summary.plannedSessions)")
                if summary.plannedSessions > 0 {
                    let pct = min(100, Int((Double(summary.completedSessions) / Double(summary.plannedSessions)) * 100))
                    LabeledContent("Completion", value: "\(pct)%")
                }
                LabeledContent("Total Volume", value: String(format: "%.0f kg", summary.totalVolumeKg))
            }

            Section("AI & Velocity Reports") {
                Label("On-demand cycle reports and Velocity-at-Load summaries will plug in cleanly via CycleSummaryDTO in Plan 2 / Phase 2.", systemImage: "sparkles")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("\(summary.cycleName) · Run #\(summary.runNumber)")
        .navigationBarTitleDisplayMode(.inline)
    }
}
