import XCTest
@testable import DownloadManager

final class SpeedCalculatorTests: XCTestCase {
    func testSpeedUpdatesWithinWindow() {
        let calc = SpeedCalculator(windowSeconds: 3)
        calc.addSample(bytes: 1_000_000, at: Date(timeIntervalSince1970: 1000))
        calc.addSample(bytes: 2_000_000, at: Date(timeIntervalSince1970: 1001))
        calc.addSample(bytes: 3_000_000, at: Date(timeIntervalSince1970: 1002))
        // 2MB over 2s = 1MB/s
        let speed = calc.averageSpeed(at: Date(timeIntervalSince1970: 1002))
        XCTAssertEqual(speed, 1_000_000, accuracy: 1_000)
    }

    func testSpeedDropsOldSamples() {
        let calc = SpeedCalculator(windowSeconds: 2)
        calc.addSample(bytes: 1_000_000, at: Date(timeIntervalSince1970: 1000))
        calc.addSample(bytes: 2_000_000, at: Date(timeIntervalSince1970: 1003))
        // Only most recent sample: 1MB over 0s = single point has no delta, returns bytes
        let speed = calc.averageSpeed(at: Date(timeIntervalSince1970: 1003))
        XCTAssertEqual(speed, 2_000_000, accuracy: 1_000)
    }

    func testZeroSamples() {
        let calc = SpeedCalculator(windowSeconds: 3)
        XCTAssertEqual(calc.averageSpeed(at: Date()), 0)
    }

    func testSingleSample() {
        let calc = SpeedCalculator(windowSeconds: 3)
        calc.addSample(bytes: 500_000, at: Date(timeIntervalSince1970: 1000))
        let speed = calc.averageSpeed(at: Date(timeIntervalSince1970: 1000))
        XCTAssertEqual(speed, 0) // no time delta with single point
    }
}
