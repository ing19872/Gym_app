import Accelerate
import Foundation

public enum TrajectorySmoother: Sendable {
    /// Recommends an odd Savitzky-Golay smoothing window scaled to capture frame rate
    /// (9 samples at 60 fps, 15 samples at 120 fps).
    public static func recommendedWindow(fps: Int) -> Int {
        switch fps {
        case ..<45: 5
        case 45..<90: 9
        default: 15
        }
    }

    /// Applies a zero-phase quadratic (polynomial order 2) Savitzky-Golay smoothing filter
    /// via `Accelerate` (`vDSP_convD`) to suppress high-fps pixel jitter while preserving peak curvature.
    ///
    /// Non-finite samples (`NaN` / `Infinity`) are filtered out prior to convolution so a single bad
    /// detection cannot corrupt neighbouring frames.
    ///
    /// - Note: Even mirror-reflection padding assumes near-zero velocity at the start and end of the
    ///   trajectory (ideal for completed sets starting and ending at rest). Live streaming callers
    ///   evaluating a growing buffer should allow a `windowSize / 2`-frame lookback when reading
    ///   instantaneous velocity near the leading edge.
    public static func smooth(_ samples: [MetricTrackSample], windowSize: Int = 9) -> [MetricTrackSample] {
        let finiteSamples = samples.filter {
            $0.timestampSec.isFinite && $0.xMeters.isFinite && $0.yMeters.isFinite
        }
        guard finiteSamples.count >= 5 else { return finiteSamples }

        // Clamp window to an odd integer in [5, finiteSamples.count] (or largest odd <= finiteSamples.count).
        var clamped = min(max(windowSize, 5), finiteSamples.count)
        if clamped.isMultiple(of: 2) {
            clamped -= 1
        }
        guard clamped >= 5 else { return finiteSamples }

        let kernel = savitzkyGolayQuadraticKernel(windowSize: clamped)
        let smoothedX = convolveReflectEdges(finiteSamples.map(\.xMeters), kernel: kernel)
        let smoothedY = convolveReflectEdges(finiteSamples.map(\.yMeters), kernel: kernel)

        return finiteSamples.indices.map { i in
            MetricTrackSample(
                timestampSec: finiteSamples[i].timestampSec,
                xMeters: smoothedX[i],
                yMeters: smoothedY[i]
            )
        }
    }

    /// Analytical quadratic (order 2) Savitzky-Golay smoothing weights for odd window `2m + 1`.
    static func savitzkyGolayQuadraticKernel(windowSize: Int) -> [Double] {
        let m = (windowSize - 1) / 2
        let mD = Double(m)
        let denominator = Double(windowSize) * (4.0 * mD * mD + 4.0 * mD - 3.0) / 3.0
        return (-m...m).map { k in
            let kD = Double(k)
            let numerator = 3.0 * mD * mD + 3.0 * mD - 1.0 - 5.0 * kD * kD
            return numerator / denominator
        }
    }

    private static func convolveReflectEdges(_ signal: [Double], kernel: [Double]) -> [Double] {
        let n = signal.count
        let half = kernel.count / 2

        // Mirror-reflected edge padding avoids amplifying endpoint jitter and preserves zero phase lag.
        var padded = [Double](repeating: 0.0, count: n + 2 * half)
        for k in 0..<half {
            padded[half - 1 - k] = signal[min(k + 1, n - 1)]
        }
        for i in 0..<n {
            padded[half + i] = signal[i]
        }
        for k in 0..<half {
            padded[half + n + k] = signal[max(0, n - 2 - k)]
        }

        var output = [Double](repeating: 0.0, count: n)
        // Kernel is symmetric so correlation and convolution are identical.
        vDSP_convD(
            padded, 1,
            kernel, 1,
            &output, 1,
            vDSP_Length(n),
            vDSP_Length(kernel.count)
        )
        return output
    }
}
