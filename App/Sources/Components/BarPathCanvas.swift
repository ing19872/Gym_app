import SwiftUI
import TrainingCore

/// Renders normalised 2D bar-path curves across all non-excluded repetitions using semantic colours.
public struct BarPathCanvas: View {
    public let reps: [VBTRep]

    public init(reps: [VBTRep]) {
        self.reps = reps
    }

    public var body: some View {
        let includedCount = reps.filter { !$0.isExcluded && $0.barPath.count >= 2 }.count

        Canvas { context, size in
            let activeReps = reps.filter { !$0.isExcluded && $0.barPath.count >= 2 }
            let allPoints = activeReps.flatMap(\.barPath)
            guard let minX = allPoints.map(\.xMeters).min(),
                  let maxX = allPoints.map(\.xMeters).max(),
                  let minY = allPoints.map(\.yMeters).min(),
                  let maxY = allPoints.map(\.yMeters).max() else {
                return
            }

            let spanX = max(0.25, maxX - minX)
            let spanY = max(0.25, maxY - minY)
            let pad: CGFloat = 16
            let usableW = max(1, size.width - 2 * pad)
            let usableH = max(1, size.height - 2 * pad)
            let scale = min(usableW / spanX, usableH / spanY)
            let drawnW = spanX * scale
            let drawnH = spanY * scale
            let offsetX = (size.width - drawnW) / 2.0
            let offsetY = (size.height - drawnH) / 2.0

            for (idx, rep) in activeReps.enumerated() {
                var path = Path()
                for (ptIdx, pt) in rep.barPath.enumerated() {
                    let nx = (pt.xMeters - minX) / spanX
                    let ny = 1.0 - ((pt.yMeters - minY) / spanY)
                    let point = CGPoint(x: offsetX + nx * drawnW, y: offsetY + ny * drawnH)
                    if ptIdx == 0 {
                        path.move(to: point)
                    } else {
                        path.addLine(to: point)
                    }
                }
                let strokeColour: Color = idx == 0 ? .green : Color.accentColor.opacity(0.85)
                context.stroke(path, with: .color(strokeColour), lineWidth: 3)
            }
        }
        .clipped()
        .accessibilityLabel("Bar path overlay for \(includedCount) repetitions")
    }
}

#Preview("Light Mode") {
    let samplePath = (0...10).map { i in
        BarPathPoint(xMeters: 0.5 + 0.02 * sin(Double(i) * 0.3), yMeters: 0.75 + 0.065 * Double(i))
    }
    let sampleRep = VBTRep(
        vbtSetRecordingId: UUID(),
        repNumber: 1,
        startTimestampSec: 0,
        peakTimestampSec: 0.3,
        endTimestampSec: 0.65,
        meanVelocityMps: 0.92,
        peakVelocityMps: 1.35,
        romCm: 65,
        concentricDurationMs: 650,
        eccentricDurationMs: 1100,
        barPath: samplePath
    )
    BarPathCanvas(reps: [sampleRep])
        .frame(height: 220)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 16))
        .padding()
}

#Preview("Dark Mode") {
    let samplePath = (0...10).map { i in
        BarPathPoint(xMeters: 0.5 + 0.02 * sin(Double(i) * 0.3), yMeters: 0.75 + 0.065 * Double(i))
    }
    let sampleRep = VBTRep(
        vbtSetRecordingId: UUID(),
        repNumber: 1,
        startTimestampSec: 0,
        peakTimestampSec: 0.3,
        endTimestampSec: 0.65,
        meanVelocityMps: 0.92,
        peakVelocityMps: 1.35,
        romCm: 65,
        concentricDurationMs: 650,
        eccentricDurationMs: 1100,
        barPath: samplePath
    )
    BarPathCanvas(reps: [sampleRep])
        .frame(height: 220)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 16))
        .padding()
        .preferredColorScheme(.dark)
}
