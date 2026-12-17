import Charts
import SwiftUI
import TrainingCore

public struct ExerciseProgressView: View {
    let exercise: Exercise
    let viewModel: ProgressViewModel

    @State private var points: [ExerciseProgressPoint] = []
    @State private var allVelocityPoints: [VelocityAtLoadPoint] = []
    @State private var asymmetryPoints: [UnilateralAsymmetryPoint] = []
    @State private var selectedLoadBand: Double?
    @State private var selectedRunFilter: String = "All"
    @State private var isLoading = true
    @State private var errorMessage: String?

    public init(exercise: Exercise, viewModel: ProgressViewModel) {
        self.exercise = exercise
        self.viewModel = viewModel
    }

    private var availableRunLabels: [String] {
        var labels = ["All"]
        for p in points where !labels.contains(p.runLabel) {
            labels.append(p.runLabel)
        }
        return labels
    }

    private var filteredPoints: [ExerciseProgressPoint] {
        guard selectedRunFilter != "All" else { return points }
        return points.filter { $0.runLabel == selectedRunFilter }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if isLoading {
                    ProgressView("Loading history…")
                        .frame(maxWidth: .infinity, minHeight: 180)
                } else if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red).padding()
                } else if points.isEmpty {
                    ContentUnavailableView(
                        "No Completed Sets Yet",
                        systemImage: "chart.xyaxis.line",
                        description: Text("Log completed sets for \(exercise.name) to see e1RM, volume, and cycle-over-cycle trends.")
                    )
                    .padding(.top, 32)
                } else {
                    if availableRunLabels.count > 2 {
                        Picker("Cycle Run", selection: $selectedRunFilter) {
                            ForEach(availableRunLabels, id: \.self) { label in
                                Text(label).tag(label)
                            }
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal)
                    }

                    personalRecordsSection
                    estimated1RMChartCard
                    volumeChartCard
                    velocityAtLoadChartCard
                    if exercise.isUnilateral && !asymmetryPoints.isEmpty {
                        unilateralAsymmetryChartCard
                    }
                }
            }
            .padding(.vertical)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private var personalRecordsSection: some View {
        let prs = viewModel.computePersonalRecords(from: filteredPoints)
        let unit = viewModel.displayUnit.rawValue

        return VStack(alignment: .leading, spacing: 10) {
            Text("Personal Records (\(unit))")
                .font(.headline)
                .padding(.horizontal)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                PRMetricCard(title: "Heaviest Load", value: formatMetric(prs.heaviestLoadDisplay, unit: unit))
                PRMetricCard(title: "Est. 1RM", value: formatMetric(prs.bestEstimated1RMDisplay, unit: unit))
                PRMetricCard(title: "Best 2RM", value: formatMetric(prs.best2RMDisplay, unit: unit))
                PRMetricCard(title: "Best 5RM", value: formatMetric(prs.best5RMDisplay, unit: unit))
            }
            .padding(.horizontal)
        }
    }

    private var estimated1RMChartCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Top Weight & Est. 1RM (\(viewModel.displayUnit.rawValue))")
                .font(.headline)

            Chart(filteredPoints) { point in
                LineMark(
                    x: .value("Date", point.sessionDate),
                    y: .value("Est. 1RM", point.estimated1RMDisplay)
                )
                .foregroundStyle(by: .value("Run", point.runLabel))
                .interpolationMethod(.catmullRom)

                PointMark(
                    x: .value("Date", point.sessionDate),
                    y: .value("Est. 1RM", point.estimated1RMDisplay)
                )
                .foregroundStyle(by: .value("Run", point.runLabel))
            }
            .frame(height: 220)
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }

    private var volumeChartCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Session Volume (\(viewModel.displayUnit.rawValue))")
                .font(.headline)

            Chart(filteredPoints) { point in
                BarMark(
                    x: .value("Date", point.sessionDate, unit: .day),
                    y: .value("Volume", point.volumeDisplay)
                )
                .foregroundStyle(by: .value("Run", point.runLabel))
                .cornerRadius(4)
            }
            .frame(height: 180)
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }

    private var availableLoadBands: [Double] {
        let rounded = Set(allVelocityPoints.map { ($0.loadDisplay / 5.0).rounded() * 5.0 })
        return rounded.sorted()
    }

    private var bandFilteredVelocityPoints: [VelocityAtLoadPoint] {
        guard let target = selectedLoadBand, target > 0 else { return allVelocityPoints }
        return allVelocityPoints.filter { abs($0.loadDisplay - target) / target * 100.0 <= 5.0 }
    }

    private var velocityDeltaBanner: String? {
        let pts = bandFilteredVelocityPoints
        guard let first = pts.first, let last = pts.last, pts.count >= 2 else { return nil }
        let delta = last.meanVelocityMps - first.meanVelocityMps
        let sign = delta >= 0 ? "+" : ""
        return String(format: "%@%.2f m/s from %@ to %@", sign, delta, first.runLabel, last.runLabel)
    }

    private var velocityAtLoadChartCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Velocity-at-Load", systemImage: "speedometer")
                    .font(.headline)
                Spacer()
                if !availableLoadBands.isEmpty {
                    Picker("Load Band", selection: $selectedLoadBand) {
                        Text("All Loads").tag(Double?.none)
                        ForEach(availableLoadBands, id: \.self) { band in
                            Text(String(format: "%.0f %@ (±5%%)", band, viewModel.displayUnit.rawValue))
                                .tag(Double?.some(band))
                        }
                    }
                    .pickerStyle(.menu)
                }
            }

            if bandFilteredVelocityPoints.isEmpty {
                Text("Record VBT sets for \(exercise.name) to track velocity-at-load across cycles.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                if let banner = velocityDeltaBanner {
                    Text(banner)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.green.opacity(0.14), in: Capsule())
                }

                Chart(bandFilteredVelocityPoints) { point in
                    LineMark(
                        x: .value("Date", point.sessionDate),
                        y: .value("Mean Velocity", point.meanVelocityMps)
                    )
                    .foregroundStyle(by: .value("Run", point.runLabel))
                    .interpolationMethod(.catmullRom)

                    PointMark(
                        x: .value("Date", point.sessionDate),
                        y: .value("Mean Velocity", point.meanVelocityMps)
                    )
                    .foregroundStyle(by: .value("Run", point.runLabel))
                }
                .chartYAxisLabel("m/s")
                .frame(height: 200)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }

    private var unilateralAsymmetryChartCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Left vs. Right Velocity Asymmetry", systemImage: "arrow.left.arrow.right")
                .font(.headline)

            Chart(asymmetryPoints) { point in
                BarMark(
                    x: .value("Date", point.sessionDate, unit: .day),
                    y: .value("Asymmetry %", point.asymmetryPct)
                )
                .foregroundStyle(point.asymmetryPct > 10.0 ? Color.orange : Color.accentColor)
                .cornerRadius(4)
            }
            .chartYAxisLabel("%")
            .frame(height: 160)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let loadedPoints = viewModel.loadExerciseProgress(exerciseId: exercise.id)
            async let loadedVBT = viewModel.loadVelocityAtLoad(exerciseId: exercise.id)
            async let loadedAsym = viewModel.loadUnilateralAsymmetry(exerciseId: exercise.id)
            points = try await loadedPoints
            allVelocityPoints = try await loadedVBT
            asymmetryPoints = try await loadedAsym
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func formatMetric(_ value: Double?, unit: String) -> String {
        guard let value, value > 0 else { return "—" }
        return String(format: "%.1f %@", value, unit)
    }
}

private struct PRMetricCard: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.monospacedDigit().weight(.bold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
