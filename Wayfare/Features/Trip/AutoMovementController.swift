import Foundation
import Observation
import WayfareCore

@MainActor
@Observable
final class AutoMovementController {
    private(set) var isRunning = false
    private(set) var position: Coordinate?
    private(set) var heading: Double = 0
    private(set) var speedKmh: Double = 0

    /// Default is driving so location consumers classify motion as automotive.
    var mode: AutoMover.Mode = .drive
    /// Upper bound for the cruise speed in km/h. 65 km/h ~ 40 mph.
    var maximumSpeedKmh: Double = 65

    @ObservationIgnored private var mover: AutoMover?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored var onPosition: ((Coordinate) -> Void)?

    func start(at coordinate: Coordinate) {
        guard coordinate.isValid else { return }
        stop()
        position = coordinate

        var m = AutoMover(
            anchor: coordinate,
            mode: mode,
            heading: Double.random(in: 0..<360),
            seed: UInt64.random(in: 1...UInt64.max)
        )
        m.targetSpeed = min(maximumSpeedKmh / 3.6, mode.maxSpeed)
        if mode == .drive {
            m.turnRate = 2.5
            m.roamRadius = 2000
        }
        mover = m
        heading = m.heading
        isRunning = true

        task = Task { [weak self] in
            let clock = ContinuousClock()
            var previous = clock.now
            while !Task.isCancelled {
                try? await clock.sleep(for: .milliseconds(250))
                guard let self, !Task.isCancelled, var m = self.mover else { return }
                let now = clock.now
                let comps = (now - previous).components
                let dt = min(0.5, max(0, Double(comps.seconds) + Double(comps.attoseconds) / 1e18))
                previous = now
                let next = m.step(dt: dt)
                self.mover = m
                self.position = next
                self.heading = m.heading
                self.speedKmh = m.speed * 3.6
                self.onPosition?(next)
            }
        }
    }

    func setMode(_ mode: AutoMover.Mode) {
        self.mode = mode
        mover?.mode = mode
        mover?.targetSpeed = min(maximumSpeedKmh / 3.6, mode.maxSpeed)
    }

    func stop() {
        task?.cancel()
        task = nil
        mover = nil
        speedKmh = 0
        isRunning = false
    }
}