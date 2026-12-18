import Foundation
import Testing
@testable import VBTMath

struct JumpHeightMathTests {
    @Test("Flight time converts accurately to jump height and takeoff velocity")
    func flightTimeToHeightAndVelocity() {
        // 0.60 s flight time -> h = 0.125 * 9.80665 * 0.36 = 0.44129925 m (44.129925 cm)
        let heightCm = JumpHeightMath.jumpHeightCm(flightTimeSeconds: 0.60)
        #expect(abs(heightCm - 44.129925) < 1e-4)

        // v = 0.5 * 9.80665 * 0.60 = 2.941995 m/s
        let vTakeoff = JumpHeightMath.takeoffVelocityMps(flightTimeSeconds: 0.60)
        #expect(abs(vTakeoff - 2.941995) < 1e-5)
    }

    @Test("RSI computes height-to-contact ratio and guards invalid inputs")
    func rsiCalculationAndGuards() {
        let metrics = JumpHeightMath.metrics(
            flightTimeSeconds: 0.50,
            groundContactSeconds: 0.25
        )
        #expect(abs(metrics.jumpHeightCm - 30.64578) < 1e-3)
        #expect(metrics.reactiveStrengthIndex != nil)
        #expect(abs((metrics.reactiveStrengthIndex ?? 0) - (metrics.jumpHeightMeters / 0.25)) < 1e-9)

        #expect(JumpHeightMath.jumpHeightCm(flightTimeSeconds: 0) == 0)
        #expect(JumpHeightMath.jumpHeightCm(flightTimeSeconds: -0.4) == 0)
        #expect(JumpHeightMath.reactiveStrengthIndex(jumpHeightMeters: 0.4, groundContactSeconds: 0) == nil)
    }

    @Test("JumpTrackingMode encodes and decodes cleanly")
    func trackingModeCodable() throws {
        let data = try JSONEncoder().encode(JumpTrackingMode.jumpHeight)
        let decoded = try JSONDecoder().decode(JumpTrackingMode.self, from: data)
        #expect(decoded == .jumpHeight)
    }
}
