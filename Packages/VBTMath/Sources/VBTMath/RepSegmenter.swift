import Foundation

/// Movement-specific segmentation profiles matching strength & conditioning biomechanics.
public enum SegmentationProfile: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
    /// Squats, bench press, deadlifts, rows, and overhead presses.
    case standardStrength
    /// Hang power cleans, full cleans, snatches, and high pulls (ignores post-catch recovery stand-up).
    case olympicPull
    /// Drop box jumps, countermovement jumps, RDL jumps, and continuous pogos.
    case jump
}

/// A metric 2D bar-path coordinate in metres (`yMeters` increases upwards).
public struct PathPoint: Codable, Equatable, Hashable, Sendable {
    public let xMeters: Double
    public let yMeters: Double

    public init(xMeters: Double, yMeters: Double) {
        self.xMeters = xMeters
        self.yMeters = yMeters
    }
}

/// A single segmented repetition with concentric velocity, range of motion, phase durations,
/// and a downsampled bar path suitable for UI Canvas rendering and JSON persistence.
public struct SegmentedRep: Codable, Equatable, Hashable, Sendable {
    public let repNumber: Int
    public let startTimestampSec: Double
    public let peakTimestampSec: Double
    public let endTimestampSec: Double
    public let meanVelocityMps: Double
    public let peakVelocityMps: Double
    public let romCm: Double
    public let concentricDurationMs: Int
    public let eccentricDurationMs: Int
    public let barPath: [PathPoint]

    public init(
        repNumber: Int,
        startTimestampSec: Double,
        peakTimestampSec: Double,
        endTimestampSec: Double,
        meanVelocityMps: Double,
        peakVelocityMps: Double,
        romCm: Double,
        concentricDurationMs: Int,
        eccentricDurationMs: Int,
        barPath: [PathPoint]
    ) {
        self.repNumber = repNumber
        self.startTimestampSec = startTimestampSec
        self.peakTimestampSec = peakTimestampSec
        self.endTimestampSec = endTimestampSec
        self.meanVelocityMps = meanVelocityMps
        self.peakVelocityMps = peakVelocityMps
        self.romCm = romCm
        self.concentricDurationMs = concentricDurationMs
        self.eccentricDurationMs = eccentricDurationMs
        self.barPath = barPath
    }
}

/// Segments a continuous velocity stream into discrete repetitions using movement-specific state machines.
public enum RepSegmenter: Sendable {
    private static let maxBarPathPoints = 60
    private static let minConcentricDurationSec = 0.05

    /// Segments `samples` into repetitions according to the selected movement `profile`.
    /// - Parameters:
    ///   - samples: Chronologically ordered smoothed velocity samples.
    ///   - profile: Biomechanical state machine to apply.
    ///   - minRomMeters: Minimum vertical displacement (in metres) required to accept a repetition.
    /// - Returns: Accepted repetitions numbered sequentially from 1.
    public static func segment(
        samples: [VelocitySample],
        profile: SegmentationProfile,
        minRomMeters: Double = 0.15
    ) -> [SegmentedRep] {
        guard samples.count >= 2, minRomMeters.isFinite, minRomMeters > 0 else {
            return []
        }

        let cleanSamples = samples.filter {
            $0.timestampSec.isFinite && $0.xMeters.isFinite && $0.yMeters.isFinite && $0.vyMps.isFinite
        }
        guard cleanSamples.count >= 2 else {
            return []
        }

        switch profile {
        case .standardStrength:
            return segmentStandardStrength(samples: cleanSamples, minRomMeters: minRomMeters)
        case .olympicPull:
            return segmentOlympicPull(samples: cleanSamples, minRomMeters: minRomMeters)
        case .jump:
            return segmentJump(samples: cleanSamples, minRomMeters: minRomMeters)
        }
    }

    // MARK: - Standard Strength State Machine

    private enum StandardState {
        case idle
        case eccentric(startIdx: Int, startY: Double, minY: Double, lastMovingIdx: Int)
        case bottomPause(eccStartIdx: Int, eccEndIdx: Int, pauseStartSec: Double)
        case concentric(eccDurationMs: Int, startIdx: Int)
    }

    private static func segmentStandardStrength(
        samples: [VelocitySample],
        minRomMeters: Double
    ) -> [SegmentedRep] {
        let eccentricOnsetVy = -0.08
        let eccentricEndVy = -0.04
        let concentricOnsetVy = 0.08
        let concentricEndVy = 0.03
        let maxBottomPauseSec = 10.0

        var state: StandardState = .idle
        var reps: [SegmentedRep] = []
        var lastRepEndIdx = 0

        for i in 0..<samples.count {
            let sample = samples[i]
            let vy = sample.vyMps

            switch state {
            case .idle:
                if vy < eccentricOnsetVy {
                    let eccStart = backtrackDescentStart(in: samples, from: i, lowerBound: lastRepEndIdx, stopThreshold: -0.02)
                    state = .eccentric(startIdx: eccStart, startY: samples[eccStart].yMeters, minY: sample.yMeters, lastMovingIdx: i)
                } else if vy > concentricOnsetVy {
                    let concStart = backtrackAscentStart(in: samples, from: i, lowerBound: lastRepEndIdx, stopThreshold: 0.02)
                    state = .concentric(eccDurationMs: 0, startIdx: concStart)
                }

            case let .eccentric(startIdx, startY, minY, lastMovingIdx):
                let updatedMinY = min(minY, sample.yMeters)
                if vy < eccentricEndVy {
                    state = .eccentric(startIdx: startIdx, startY: startY, minY: updatedMinY, lastMovingIdx: i)
                } else if vy > concentricOnsetVy {
                    let concStart = backtrackAscentStart(in: samples, from: i, lowerBound: startIdx, stopThreshold: 0.02)
                    let eccDurationSec = max(0.0, samples[concStart].timestampSec - samples[startIdx].timestampSec)
                    let eccRom = startY - updatedMinY
                    let eccMs = eccRom >= minRomMeters ? Int((eccDurationSec * 1000.0).rounded()) : 0
                    state = .concentric(eccDurationMs: eccMs, startIdx: concStart)
                } else {
                    let eccRom = startY - updatedMinY
                    if eccRom >= minRomMeters {
                        state = .bottomPause(
                            eccStartIdx: startIdx,
                            eccEndIdx: lastMovingIdx,
                            pauseStartSec: sample.timestampSec
                        )
                    } else {
                        // Discard tiny downward fidgets/settles (< minRomMeters) once motion stalls.
                        state = .idle
                    }
                }

            case let .bottomPause(eccStartIdx, eccEndIdx, pauseStartSec):
                if vy > concentricOnsetVy {
                    let concStart = backtrackAscentStart(in: samples, from: i, lowerBound: eccEndIdx, stopThreshold: 0.02)
                    let eccDurationSec = max(0.0, samples[eccEndIdx].timestampSec - samples[eccStartIdx].timestampSec)
                    let eccMs = Int((eccDurationSec * 1000.0).rounded())
                    state = .concentric(eccDurationMs: eccMs, startIdx: concStart)
                } else if vy < eccentricOnsetVy {
                    state = .eccentric(startIdx: eccStartIdx, startY: samples[eccStartIdx].yMeters, minY: sample.yMeters, lastMovingIdx: i)
                } else if sample.timestampSec - pauseStartSec > maxBottomPauseSec {
                    state = .idle
                }

            case let .concentric(eccDurationMs, startIdx):
                if vy <= concentricEndVy {
                    if let built = buildRep(
                        repNumber: reps.count + 1,
                        samples: samples,
                        startIdx: startIdx,
                        endIdx: i,
                        eccentricDurationMs: eccDurationMs,
                        minRomMeters: minRomMeters,
                        minPeakVelocityMps: nil
                    ) {
                        reps.append(built.rep)
                        lastRepEndIdx = built.endIdx
                    }
                    if vy < eccentricOnsetVy {
                        let eccStart = backtrackDescentStart(in: samples, from: i, lowerBound: lastRepEndIdx, stopThreshold: -0.02)
                        state = .eccentric(startIdx: eccStart, startY: samples[eccStart].yMeters, minY: sample.yMeters, lastMovingIdx: i)
                    } else {
                        state = .idle
                    }
                }
            }
        }

        // Finalise an in-progress concentric phase if the clip ends right at lockout.
        if case let .concentric(eccDurationMs, startIdx) = state {
            if let built = buildRep(
                repNumber: reps.count + 1,
                samples: samples,
                startIdx: startIdx,
                endIdx: samples.count - 1,
                eccentricDurationMs: eccDurationMs,
                minRomMeters: minRomMeters,
                minPeakVelocityMps: nil
            ) {
                reps.append(built.rep)
            }
        }

        return reps
    }

    // MARK: - Olympic Pull State Machine

    private enum OlympicPullState {
        case ready
        case pulling(startIdx: Int)
        /// Waiting after pull apex for either the catch descent (`vy < -0.15`) or a full rest pause
        /// (e.g. a brisk floor-to-hang pickup that settles at hip hang without a catch).
        case awaitingCatchOrSettle(pullStartY: Double, pullRomMeters: Double, settledSinceSec: Double?)
        /// Bar is dropping into the catch (shallow power clean OR deep full squat clean) or lowering to hang.
        case inCatchDescent(pullStartY: Double, pullRomMeters: Double, descentStartSec: Double, minY: Double, settledSinceSec: Double?)
        /// Athlete is standing up from the catch; ignore upward motion until rack settle or lowering from rack.
        case recoveryStandUp(settledSinceSec: Double?)
    }

    private static func segmentOlympicPull(
        samples: [VelocitySample],
        minRomMeters: Double
    ) -> [SegmentedRep] {
        let pullOnsetVy = 0.15
        let pullEndVy = 0.05
        let descentVy = -0.15
        let settleVelocityLimit = 0.15
        let postApexSettleSec = 0.25
        let postDescentSettleSec = 0.20
        let rackSettleSec = 0.25
        let minControlledLoweringSec = 0.55
        let minExplosivePeakVy = 0.70

        var state: OlympicPullState = .ready
        var reps: [SegmentedRep] = []
        var lastRepEndIdx = 0

        for i in 0..<samples.count {
            let sample = samples[i]
            let vy = sample.vyMps

            switch state {
            case .ready:
                if vy > pullOnsetVy {
                    let startIdx = backtrackAscentStart(in: samples, from: i, lowerBound: lastRepEndIdx, stopThreshold: 0.03)
                    state = .pulling(startIdx: startIdx)
                }

            case let .pulling(startIdx):
                if vy <= pullEndVy {
                    if let built = buildRep(
                        repNumber: reps.count + 1,
                        samples: samples,
                        startIdx: startIdx,
                        endIdx: i,
                        eccentricDurationMs: 0,
                        minRomMeters: minRomMeters,
                        minPeakVelocityMps: minExplosivePeakVy
                    ) {
                        reps.append(built.rep)
                        lastRepEndIdx = built.endIdx
                        let pullStartY = samples[startIdx].yMeters
                        let romMeters = built.rep.romCm / 100.0
                        if vy < descentVy {
                            state = .inCatchDescent(
                                pullStartY: pullStartY,
                                pullRomMeters: romMeters,
                                descentStartSec: sample.timestampSec,
                                minY: sample.yMeters,
                                settledSinceSec: nil
                            )
                        } else {
                            state = .awaitingCatchOrSettle(
                                pullStartY: pullStartY,
                                pullRomMeters: romMeters,
                                settledSinceSec: abs(vy) < settleVelocityLimit ? sample.timestampSec : nil
                            )
                        }
                    } else {
                        state = .ready
                    }
                }

            case let .awaitingCatchOrSettle(pullStartY, pullRomMeters, settledSinceSec):
                if vy < descentVy {
                    state = .inCatchDescent(
                        pullStartY: pullStartY,
                        pullRomMeters: pullRomMeters,
                        descentStartSec: sample.timestampSec,
                        minY: sample.yMeters,
                        settledSinceSec: nil
                    )
                } else if abs(vy) < settleVelocityLimit {
                    let since = settledSinceSec ?? sample.timestampSec
                    if sample.timestampSec - since >= postApexSettleSec {
                        // Bar settled cleanly without a catch (e.g. brisk floor-to-hang pickup).
                        lastRepEndIdx = i
                        state = .ready
                    } else {
                        state = .awaitingCatchOrSettle(pullStartY: pullStartY, pullRomMeters: pullRomMeters, settledSinceSec: since)
                    }
                } else {
                    state = .awaitingCatchOrSettle(pullStartY: pullStartY, pullRomMeters: pullRomMeters, settledSinceSec: nil)
                }

            case let .inCatchDescent(pullStartY, pullRomMeters, descentStartSec, minY, settledSinceSec):
                let updatedMinY = min(minY, sample.yMeters)
                if vy > pullOnsetVy {
                    let descentDuration = sample.timestampSec - descentStartSec
                    let returnedNearStart = updatedMinY <= pullStartY + 0.15 * pullRomMeters
                    if descentDuration >= minControlledLoweringSec && returnedNearStart {
                        // Controlled lowering all the way back to hang/floor followed by an immediate touch-and-go pull.
                        let startIdx = backtrackAscentStart(in: samples, from: i, lowerBound: lastRepEndIdx, stopThreshold: 0.03)
                        state = .pulling(startIdx: startIdx)
                    } else {
                        // Rapid catch dip (power clean OR deep squat clean) followed by recovery stand-up: ignore stand-up.
                        state = .recoveryStandUp(settledSinceSec: nil)
                    }
                } else if abs(vy) < settleVelocityLimit {
                    let since = settledSinceSec ?? sample.timestampSec
                    if sample.timestampSec - since >= postDescentSettleSec {
                        // Bar came to rest after lowering (e.g. clean pull returned to hang/floor).
                        lastRepEndIdx = i
                        state = .ready
                    } else {
                        state = .inCatchDescent(
                            pullStartY: pullStartY,
                            pullRomMeters: pullRomMeters,
                            descentStartSec: descentStartSec,
                            minY: updatedMinY,
                            settledSinceSec: since
                        )
                    }
                } else {
                    state = .inCatchDescent(
                        pullStartY: pullStartY,
                        pullRomMeters: pullRomMeters,
                        descentStartSec: descentStartSec,
                        minY: updatedMinY,
                        settledSinceSec: nil
                    )
                }

            case let .recoveryStandUp(settledSinceSec):
                if vy < descentVy {
                    // Athlete finished standing up and is now lowering the bar from the rack back to hang/floor.
                    lastRepEndIdx = i
                    state = .ready
                } else if abs(vy) < settleVelocityLimit {
                    let since = settledSinceSec ?? sample.timestampSec
                    if sample.timestampSec - since >= rackSettleSec {
                        lastRepEndIdx = i
                        state = .ready
                    } else {
                        state = .recoveryStandUp(settledSinceSec: since)
                    }
                } else {
                    // Still standing up from the catch: ignore upward velocity completely.
                    state = .recoveryStandUp(settledSinceSec: nil)
                }
            }
        }

        if case let .pulling(startIdx) = state {
            if let built = buildRep(
                repNumber: reps.count + 1,
                samples: samples,
                startIdx: startIdx,
                endIdx: samples.count - 1,
                eccentricDurationMs: 0,
                minRomMeters: minRomMeters,
                minPeakVelocityMps: minExplosivePeakVy
            ) {
                reps.append(built.rep)
            }
        }

        return reps
    }

    // MARK: - Jump State Machine

    private enum JumpState {
        case ready
        case descending(startIdx: Int, lastMovingIdx: Int, settledSinceSec: Double?)
        case propulsion(eccDurationMs: Int, startIdx: Int)
        case landingCooldown(sawDescent: Bool, settledSinceSec: Double?, descentStartIdx: Int?)
    }

    private static func segmentJump(
        samples: [VelocitySample],
        minRomMeters: Double
    ) -> [SegmentedRep] {
        let dropOnsetVy = -0.15
        let propulsionOnsetVy = 0.15
        let apexEndVy = 0.05
        let settleVelocityLimit = 0.15
        let landingSettleDurationSec = 0.15
        let descendingTimeoutSec = 0.45
        let continuousReboundVy = 0.80
        let minBallisticPeakVy = 1.00

        var state: JumpState = .ready
        var reps: [SegmentedRep] = []
        var lastRepEndIdx = 0

        for i in 0..<samples.count {
            let sample = samples[i]
            let vy = sample.vyMps

            switch state {
            case .ready:
                if vy < dropOnsetVy {
                    let eccStart = backtrackDescentStart(in: samples, from: i, lowerBound: lastRepEndIdx, stopThreshold: -0.03)
                    state = .descending(startIdx: eccStart, lastMovingIdx: i, settledSinceSec: nil)
                } else if vy > propulsionOnsetVy {
                    // Also supports static concentric-only squat jumps without countermovement.
                    let startIdx = backtrackAscentStart(in: samples, from: i, lowerBound: lastRepEndIdx, stopThreshold: 0.03)
                    state = .propulsion(eccDurationMs: 0, startIdx: startIdx)
                }

            case let .descending(eccStartIdx, lastMovingIdx, settledSinceSec):
                if vy > propulsionOnsetVy {
                    let startIdx = backtrackAscentStart(in: samples, from: i, lowerBound: eccStartIdx, stopThreshold: 0.03)
                    let eccEndIdx = settledSinceSec == nil ? startIdx : lastMovingIdx
                    let eccDurationSec = max(0.0, samples[eccEndIdx].timestampSec - samples[eccStartIdx].timestampSec)
                    let eccMs = Int((eccDurationSec * 1000.0).rounded())
                    state = .propulsion(eccDurationMs: eccMs, startIdx: startIdx)
                } else if vy < -0.10 {
                    state = .descending(startIdx: eccStartIdx, lastMovingIdx: i, settledSinceSec: nil)
                } else if abs(vy) < settleVelocityLimit {
                    let since = settledSinceSec ?? sample.timestampSec
                    if sample.timestampSec - since >= descendingTimeoutSec {
                        // Athlete paused after bending down or stepping off a box without jumping: reset cleanly.
                        state = .ready
                    } else {
                        state = .descending(startIdx: eccStartIdx, lastMovingIdx: lastMovingIdx, settledSinceSec: since)
                    }
                } else {
                    state = .descending(startIdx: eccStartIdx, lastMovingIdx: lastMovingIdx, settledSinceSec: nil)
                }

            case let .propulsion(eccDurationMs, startIdx):
                if vy <= apexEndVy {
                    if let built = buildRep(
                        repNumber: reps.count + 1,
                        samples: samples,
                        startIdx: startIdx,
                        endIdx: i,
                        eccentricDurationMs: eccDurationMs,
                        minRomMeters: minRomMeters,
                        minPeakVelocityMps: minBallisticPeakVy
                    ) {
                        reps.append(built.rep)
                        lastRepEndIdx = built.endIdx
                        state = .landingCooldown(sawDescent: false, settledSinceSec: nil, descentStartIdx: nil)
                    } else {
                        state = .ready
                    }
                }

            case let .landingCooldown(sawDescent, settledSinceSec, descentStartIdx):
                if vy < dropOnsetVy {
                    let nextDescentStart = descentStartIdx ?? backtrackDescentStart(
                        in: samples,
                        from: i,
                        lowerBound: lastRepEndIdx,
                        stopThreshold: -0.03
                    )
                    state = .landingCooldown(sawDescent: true, settledSinceSec: nil, descentStartIdx: nextDescentStart)
                } else if sawDescent && vy >= continuousReboundVy {
                    // Immediate explosive rebound (e.g. continuous Deep Squat Pogos without a full landing pause).
                    let bound = descentStartIdx ?? lastRepEndIdx
                    let startIdx = backtrackAscentStart(in: samples, from: i, lowerBound: bound, stopThreshold: 0.03)
                    let eccMs: Int
                    if let eccStart = descentStartIdx {
                        eccMs = Int((max(0.0, samples[startIdx].timestampSec - samples[eccStart].timestampSec) * 1000.0).rounded())
                    } else {
                        eccMs = 0
                    }
                    state = .propulsion(eccDurationMs: eccMs, startIdx: startIdx)
                } else if abs(vy) < settleVelocityLimit {
                    let since = settledSinceSec ?? sample.timestampSec
                    if sample.timestampSec - since >= landingSettleDurationSec {
                        lastRepEndIdx = i
                        state = .ready
                    } else {
                        state = .landingCooldown(sawDescent: sawDescent, settledSinceSec: since, descentStartIdx: descentStartIdx)
                    }
                } else {
                    // Small upward landing settle oscillation (< continuousReboundVy): remain in cooldown.
                    state = .landingCooldown(sawDescent: sawDescent, settledSinceSec: nil, descentStartIdx: descentStartIdx)
                }
            }
        }

        if case let .propulsion(eccDurationMs, startIdx) = state {
            if let built = buildRep(
                repNumber: reps.count + 1,
                samples: samples,
                startIdx: startIdx,
                endIdx: samples.count - 1,
                eccentricDurationMs: eccDurationMs,
                minRomMeters: minRomMeters,
                minPeakVelocityMps: minBallisticPeakVy
            ) {
                reps.append(built.rep)
            }
        }

        return reps
    }

    // MARK: - Helpers

    /// Walks back from the velocity-threshold crossing to the turnaround frame so ROM and mean velocity
    /// include the initial ramp without absorbing a preceding static hold.
    private static func backtrackAscentStart(
        in samples: [VelocitySample],
        from onsetIdx: Int,
        lowerBound: Int,
        stopThreshold: Double
    ) -> Int {
        var idx = onsetIdx
        while idx > lowerBound && samples[idx - 1].vyMps > stopThreshold {
            idx -= 1
        }
        // Step one frame further onto the local minimum if velocity just crossed zero there.
        if idx > lowerBound && samples[idx - 1].yMeters < samples[idx].yMeters && samples[idx - 1].vyMps >= -stopThreshold {
            idx -= 1
        }
        return idx
    }

    private static func backtrackDescentStart(
        in samples: [VelocitySample],
        from onsetIdx: Int,
        lowerBound: Int,
        stopThreshold: Double
    ) -> Int {
        var idx = onsetIdx
        while idx > lowerBound && samples[idx - 1].vyMps < stopThreshold {
            idx -= 1
        }
        return idx
    }

    private static func buildRep(
        repNumber: Int,
        samples: [VelocitySample],
        startIdx: Int,
        endIdx: Int,
        eccentricDurationMs: Int,
        minRomMeters: Double,
        minPeakVelocityMps: Double?
    ) -> (rep: SegmentedRep, endIdx: Int)? {
        guard startIdx >= 0, endIdx > startIdx, endIdx < samples.count else {
            return nil
        }

        let startSample = samples[startIdx]

        // Anchor the concentric end at the exact apex (`maxYIdx`) within `startIdx...endIdx`
        // so `romCm`, `concentricDurationMs`, `meanVelocityMps`, and `barPath` are physically consistent.
        var maxY = startSample.yMeters
        var maxYIdx = startIdx
        for k in startIdx...endIdx {
            let s = samples[k]
            if s.yMeters > maxY {
                maxY = s.yMeters
                maxYIdx = k
            }
        }

        guard maxYIdx > startIdx else {
            return nil
        }

        let endSample = samples[maxYIdx]
        let durationSec = endSample.timestampSec - startSample.timestampSec
        guard durationSec.isFinite, durationSec > minConcentricDurationSec else {
            return nil
        }

        let romMeters = endSample.yMeters - startSample.yMeters
        guard romMeters.isFinite, romMeters >= minRomMeters else {
            return nil
        }

        var peakVy = -Double.infinity
        var peakIdx = startIdx
        for k in startIdx...maxYIdx {
            let s = samples[k]
            if s.vyMps > peakVy {
                peakVy = s.vyMps
                peakIdx = k
            }
        }

        guard peakVy.isFinite, peakVy > 0 else {
            return nil
        }

        if let minPeak = minPeakVelocityMps, peakVy < minPeak {
            return nil
        }

        // Exact physical mean vertical velocity over the concentric interval (displacement / duration).
        let meanVy = romMeters / durationSec
        guard meanVy.isFinite, meanVy > 0 else {
            return nil
        }

        let path = downsampleBarPath(samples[startIdx...maxYIdx], maxPoints: maxBarPathPoints)

        let rep = SegmentedRep(
            repNumber: repNumber,
            startTimestampSec: startSample.timestampSec,
            peakTimestampSec: samples[peakIdx].timestampSec,
            endTimestampSec: endSample.timestampSec,
            meanVelocityMps: meanVy,
            peakVelocityMps: peakVy,
            romCm: romMeters * 100.0,
            concentricDurationMs: Int((durationSec * 1000.0).rounded()),
            eccentricDurationMs: max(0, eccentricDurationMs),
            barPath: path
        )
        return (rep, maxYIdx)
    }

    private static func downsampleBarPath(
        _ slice: ArraySlice<VelocitySample>,
        maxPoints: Int
    ) -> [PathPoint] {
        let count = slice.count
        guard count > 0, maxPoints >= 2 else { return [] }

        if count <= maxPoints {
            return slice.map { PathPoint(xMeters: $0.xMeters, yMeters: $0.yMeters) }
        }

        var result: [PathPoint] = []
        result.reserveCapacity(maxPoints)
        let startOffset = slice.startIndex
        let lastIndex = count - 1
        let denominator = Double(maxPoints - 1)

        for i in 0..<maxPoints {
            let relativeIdx = Int((Double(i) * Double(lastIndex) / denominator).rounded())
            let sample = slice[startOffset + relativeIdx]
            result.append(PathPoint(xMeters: sample.xMeters, yMeters: sample.yMeters))
        }
        return result
    }
}
