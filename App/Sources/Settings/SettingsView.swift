import Persistence
import SwiftUI
import TrainingCore

public struct SettingsView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    @State private var displayName: String = ""
    @State private var weightUnit: WeightUnit = .lb
    @State private var heightCmText: String = ""
    @State private var videoCapGB: Int = 5
    @State private var retentionDays: Int = 30
    @State private var usedVideoBytes: Int64 = 0
    @State private var isPruning: Bool = false
    @State private var statusMessage: String?

    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    if let statusMessage {
                        InlineBanner(
                            message: statusMessage,
                            systemImage: "info.circle.fill",
                            tone: .info
                        )
                    }

                    athleteProfileCard
                    videoStorageCard
                    sampleDataCard
                }
                .frame(maxWidth: Theme.Layout.readableMaxWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.md)
                .padding(.bottom, Theme.Spacing.xxl)
            }
            .editorialAmbientBackground(accent: Theme.TabAccent.today)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .foregroundStyle(.secondary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await saveProfile() }
                    } label: {
                        Text("Save")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Theme.TabAccent.today.onPrimary)
                            .padding(.horizontal, Theme.Spacing.md)
                            .frame(minHeight: 34)
                            .background(Theme.TabAccent.today.gradient, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .onAppear { loadFromContainer() }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Athlete Profile Card

    private var athleteProfileCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Label("ATHLETE PROFILE", systemImage: "person.crop.circle.fill")
                .font(Theme.Typography.sectionHeader)
                .tracking(0.8)
                .foregroundStyle(Theme.TabAccent.today.primary)

            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text("DISPLAY NAME")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)

                TextField("Display Name", text: $displayName)
                    .font(.body.weight(.semibold))
                    .padding(Theme.Spacing.md)
                    .frame(minHeight: 44)
                    .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
            }

            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text("PREFERRED WEIGHT UNIT")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)

                HStack(spacing: Theme.Spacing.xs) {
                    unitPill("Pounds (lb)", unit: .lb)
                    unitPill("Kilograms (kg)", unit: .kg)
                }
                .padding(Theme.Spacing.xs)
                .background(Theme.Colors.surfaceElevated, in: Capsule())
            }

            HStack(spacing: Theme.Spacing.md) {
                Text("Height (cm)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)

                Spacer()

                TextField("Optional (e.g. 175)", text: $heightCmText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .font(.body.monospacedDigit().weight(.semibold))
                    .fontDesign(.rounded)
                    .padding(.horizontal, Theme.Spacing.md)
                    .frame(width: 140, height: 42)
                    .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(Theme.Spacing.lg)
        .glassCard()
    }

    private func unitPill(_ title: String, unit: WeightUnit) -> some View {
        let isSelected = weightUnit == unit
        return Button {
            weightUnit = unit
        } label: {
            Text(title)
                .font(.subheadline.weight(isSelected ? .bold : .medium))
                .foregroundStyle(isSelected ? Theme.TabAccent.today.onPrimary : .secondary)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(
                    isSelected ? AnyShapeStyle(Theme.TabAccent.today.gradient) : AnyShapeStyle(Color.clear),
                    in: Capsule()
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - VBT Video Storage Card

    private var videoStorageCard: some View {
        let capBytes = Int64(max(1, videoCapGB)) * 1024 * 1024 * 1024
        let usageRatio = min(1.0, Double(usedVideoBytes) / Double(capBytes))
        let meterStyle: AnyShapeStyle = {
            if usageRatio > 0.90 {
                return AnyShapeStyle(Theme.Colors.coral)
            } else if usageRatio > 0.75 {
                return AnyShapeStyle(Theme.Colors.moderate)
            } else {
                return AnyShapeStyle(Theme.Colors.optimalGradient)
            }
        }()

        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Label("VBT VIDEO STORAGE", systemImage: "internaldrive.fill")
                .font(Theme.Typography.sectionHeader)
                .tracking(0.8)
                .foregroundStyle(Theme.TabAccent.today.primary)

            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                HStack {
                    Text("Used Storage")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)

                    Spacer()

                    Text("\(ByteCountFormatter.string(fromByteCount: usedVideoBytes, countStyle: .file)) / \(videoCapGB) GB")
                        .font(.subheadline.monospacedDigit().weight(.bold))
                        .fontDesign(.rounded)
                        .foregroundStyle(.primary)
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Theme.Colors.surfaceElevated)
                        Capsule()
                            .fill(meterStyle)
                            .frame(width: max(8, proxy.size.width * usageRatio))
                    }
                }
                .frame(height: 8)
            }
            .padding(Theme.Spacing.md)
            .background(Theme.Colors.surfaceElevated.opacity(0.65), in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))

            Stepper("Storage Cap: \(videoCapGB) GB", value: $videoCapGB, in: 1...50)
                .font(.subheadline.monospacedDigit().weight(.medium))
                .fontDesign(.rounded)
                .padding(Theme.Spacing.md)
                .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))

            Stepper("Auto-Prune After: \(retentionDays) days", value: $retentionDays, in: 7...180, step: 7)
                .font(.subheadline.monospacedDigit().weight(.medium))
                .fontDesign(.rounded)
                .padding(Theme.Spacing.md)
                .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))

            Button {
                Task { await pruneNow() }
            } label: {
                HStack(spacing: Theme.Spacing.sm) {
                    if isPruning {
                        ProgressView()
                            .tint(Theme.Colors.coral)
                    } else {
                        Image(systemName: "trash.slash")
                            .foregroundStyle(Theme.Colors.coral)
                    }
                    Text("Prune Unstarred Clips Now")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.Colors.coral)
                }
                .frame(maxWidth: .infinity, minHeight: Theme.Layout.minTapTarget)
                .background(Theme.Colors.coralTint, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
            }
            .buttonStyle(.plain)
            .disabled(isPruning)

            Text("Unstarred raw clips older than the retention window or above the storage cap are pruned automatically. Rep velocities and bar paths are kept permanently.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Theme.Spacing.lg)
        .glassCard()
    }

    // MARK: - Sample Data Card

    private var sampleDataCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("SAMPLE DATA")
                .font(Theme.Typography.sectionHeader)
                .tracking(0.8)
                .foregroundStyle(.secondary)
                .padding(.horizontal, Theme.Spacing.xs)

            Button {
                Task { await importSampleGPP() }
            } label: {
                HStack(spacing: Theme.Spacing.md) {
                    Image(systemName: "square.and.arrow.down")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.TabAccent.today.primary)
                        .frame(width: 34, height: 34)
                        .background(Theme.TabAccent.today.tint, in: Circle())

                    Text("Import Sample GPP Week 1")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(Theme.Spacing.lg)
                .frame(minHeight: Theme.Layout.minTapTarget)
                .glassCard()
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Actions (Preserved)

    private func loadFromContainer() {
        usedVideoBytes = container.clipStorageManager.totalVideoBytes()
        guard let user = container.currentUser else { return }
        displayName = user.displayName
        weightUnit = user.preferredWeightUnit
        heightCmText = user.heightCm.map { String(format: "%.0f", $0) } ?? ""
        videoCapGB = max(1, user.videoStorageCapMB / 1024)
        retentionDays = user.videoRetentionDays
    }

    private func pruneNow() async {
        isPruning = true
        defer { isPruning = false }
        do {
            let store = VBTRepositoryClipStoreAdapter(repository: container.vbtRecordingRepository)
            let report = try await container.clipStorageManager.pruneIfNeeded(
                capMB: videoCapGB * 1024,
                maxAgeDays: retentionDays,
                store: store
            )
            usedVideoBytes = report.remainingVideoBytes
            if report.deletedRecordingIDs.isEmpty {
                statusMessage = "No unstarred clips exceeded \(retentionDays) days or \(videoCapGB) GB."
            } else {
                let freed = ByteCountFormatter.string(fromByteCount: report.freedBytes, countStyle: .file)
                statusMessage = "Pruned \(report.deletedRecordingIDs.count) clip(s), freeing \(freed)."
            }
        } catch {
            if Task.isCancelled || error.isCancellation { return }
            statusMessage = "Prune failed: \(error.localizedDescription)"
        }
    }

    private func saveProfile() async {
        guard var user = container.currentUser else { return }
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        user.displayName = trimmedName.isEmpty ? "Athlete" : trimmedName
        user.preferredWeightUnit = weightUnit
        user.heightCm = Double(heightCmText.trimmingCharacters(in: .whitespacesAndNewlines))
        user.videoStorageCapMB = videoCapGB * 1024
        user.videoRetentionDays = retentionDays

        do {
            try await container.updateCurrentUser(user)
            dismiss()
        } catch {
            if Task.isCancelled || error.isCancellation { return }
            statusMessage = "Could not save profile: \(error.localizedDescription)"
        }
    }

    private func importSampleGPP() async {
        guard let user = container.currentUser else { return }
        do {
            let data = try TemplateJSONCodec.loadBundledGPPWeek1Data()
            let cycle = try await TemplateJSONCodec.importCycle(
                from: data,
                ownerUserId: user.id,
                exerciseRepo: container.exerciseRepository,
                programRepo: container.programRepository
            )
            statusMessage = "Imported \"\(cycle.name)\" (3 days) cleanly."
        } catch {
            if Task.isCancelled || error.isCancellation { return }
            statusMessage = "Import failed: \(error.localizedDescription)"
        }
    }
}

#Preview("Dark Mode") {
    SettingsView()
        .environment(try! AppContainer.makeInMemory())
        .preferredColorScheme(.dark)
}

#Preview("Large Dynamic Type — Dark Mode") {
    SettingsView()
        .environment(try! AppContainer.makeInMemory())
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility1)
}
