import XCTest
@testable import WayfareCore

final class AutoMoverTests: XCTestCase {
    private let origin = Coordinate(latitude: 37.3349, longitude: -122.0090)

    private func distance(_ a: Coordinate, _ b: Coordinate) -> Double {
        let R = 6371000.0
        let dLat = (b.latitude - a.latitude) * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let lat1 = a.latitude * .pi / 180
        let lat2 = b.latitude * .pi / 180
        let x = dLon * cos((lat1 + lat2) / 2)
        return (dLat * dLat + x * x).squareRoot() * R
    }

    func testEmitsDisplacement() {
        var mover = AutoMover(anchor: origin, mode: .walk, heading: 0, seed: 42)
        let after = mover.step(dt: 2)
        XCTAssertGreaterThan(distance(origin, after), 0.1)
    }

    func testSpeedRampsToCruiseAndNeverExceedsIt() {
        var mover = AutoMover(anchor: origin, mode: .walk, heading: 0, seed: 1)
        XCTAssertEqual(mover.speed, 0, accuracy: 1e-9)
        for _ in 0..<40 { _ = mover.step(dt: 1) }
        XCTAssertGreaterThan(mover.speed, 0.5)
        XCTAssertLessThanOrEqual(mover.speed, mover.targetSpeed + 1e-6)
    }

    func testDeterministicForSameSeed() {
        var a = AutoMover(anchor: origin, mode: .walk, heading: 10, seed: 99)
        var b = AutoMover(anchor: origin, mode: .walk, heading: 10, seed: 99)
        for _ in 0..<50 {
            _ = a.step(dt: 0.25)
            _ = b.step(dt: 0.25)
        }
        XCTAssertEqual(a.position.latitude, b.position.latitude, accuracy: 1e-9)
        XCTAssertEqual(a.position.longitude, b.position.longitude, accuracy: 1e-9)
    }

    func testRoamRadiusPullsBack() {
        var mover = AutoMover(anchor: origin, mode: .walk, heading: 90, seed: 7)
        mover.roamRadius = 20
        for _ in 0..<300 { _ = mover.step(dt: 1) }
        XCTAssertLessThan(distance(origin, mover.position), 100)
    }
}