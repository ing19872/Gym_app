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
            Form {
                Section("Athlete Profile") {
                    TextField("Display Name", text: $displayName)

                    Picker("Preferred Weight Unit", selection: $weightUnit) {
                        Text("Pounds (lb)").tag(WeightUnit.lb)
                        Text("Kilograms (kg)").tag(WeightUnit.kg)
                    }
                    .pickerStyle(.segmented)

                    HStack {
                        Text("Height (cm)")
                        Spacer()
                        TextField("Optional (e.g. 175)", text: $heightCmText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                }

                Section {
                    HStack {
                        Text("Used Video Storage")
                        Spacer()
                        Text(ByteCountFormatter.string(fromByteCount: usedVideoBytes, countStyle: .file))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Stepper("Storage Cap: \(videoCapGB) GB", value: $videoCapGB, in: 1...50)
                    Stepper("Auto-Prune After: \(retentionDays) days", value: $retentionDays, in: 7...180, step: 7)
                    Button("Prune Unstarred Clips Now") {
                        Task { await pruneNow() }
                    }
                    .disabled(isPruning)
                } header: {
                    Text("VBT Video Storage")
                } footer: {
                    Text("Unstarred raw clips older than the retention window or above the storage cap are pruned automatically. Rep velocities and bar paths are kept permanently.")
                }

                Section("Sample Data") {
                    Button("Import Sample GPP Week 1") {
                        Task { await importSampleGPP() }
                    }
                }

                if let statusMessage {
                    Section {
                        Text(statusMessage)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task { await saveProfile() }
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear { loadFromContainer() }
        }
    }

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
            statusMessage = "Import failed: \(error.localizedDescription)"
        }
    }
}
