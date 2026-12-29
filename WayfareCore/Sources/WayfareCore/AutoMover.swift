import Foundation

public struct AutoMover: Sendable {
    public enum Mode: String, Sendable, Codable, CaseIterable, Identifiable {
        case walk, run, cycle, drive

        public var id: String { rawValue }

        public var cruiseSpeed: Double {
            switch self {
            case .walk:  return 1.4
            case .run:   return 3.0
            case .cycle: return 6.0
            case .drive: return 15.0
            }
        }

        public var maxSpeed: Double {
            switch self {
            case .walk:  return 2.0
            case .run:   return 5.0
            case .cycle: return 8.0
            case .drive: return 25.0
            }
        }

        public var acceleration: Double {
            switch self {
            case .walk:  return 1.0
            case .run:   return 1.5
            case .cycle: return 1.2
            case .drive: return 2.5
            }
        }
    }

    public let anchor: Coordinate
    public private(set) var position: Coordinate
    public private(set) var heading: Double
    public private(set) var speed: Double
    public var mode: Mode
    public var targetSpeed: Double
    public var turnRate: Double = 6
    public var roamRadius: Double = 400

    private var rng: SplitMix64
    private var elapsed: Double = 0
    private var nextTurnAt: Double = 0
    private var turnTarget: Double

    public init(anchor: Coordinate, mode: Mode = .walk, heading: Double = 0, seed: UInt64 = 0) {
        self.anchor      = anchor
        self.position    = anchor
        self.mode        = mode
        self.heading     = heading
        self.turnTarget  = heading
        self.speed       = 0
        self.targetSpeed = mode.cruiseSpeed
        self.rng         = SplitMix64(seed: seed)
    }

    @discardableResult
    public mutating func step(dt: Double) -> Coordinate {
        guard dt > 0 else { return position }
        elapsed += dt

        var effectiveTarget = min(targetSpeed, mode.maxSpeed)
        let outsideRoam = roamRadius > 0 && Self.distance(anchor, position) > roamRadius

        if outsideRoam {
            turnTarget = Self.bearing(from: position, to: anchor)
            effectiveTarget = min(effectiveTarget, 1.5)
            nextTurnAt = elapsed + 4
        } else if elapsed >= nextTurnAt {
            let jitter = Double.random(in: -25...25, using: &rng)
            turnTarget = Self.normalizeDegrees(heading + jitter)
            nextTurnAt = elapsed + Double.random(in: 6...14, using: &rng)
        }

        let rate = mode.acceleration
        let delta = rate * dt
        if speed < effectiveTarget {
            speed = min(effectiveTarget, speed + delta)
        } else {
            speed = max(effectiveTarget, speed - delta)
        }

        let maxTurn = turnRate * dt
        var diff = (turnTarget - heading).truncatingRemainder(dividingBy: 360)
        if diff > 180 { diff -= 360 } else if diff < -180 { diff += 360 }
        heading = Self.normalizeDegrees(heading + max(-maxTurn, min(maxTurn, diff)))

        position = Self.move(from: position, bearing: heading, distance: speed * dt)
        return position
    }

    private static func distance(_ a: Coordinate, _ b: Coordinate) -> Double {
        let R = 6371000.0
        let dLat = (b.latitude - a.latitude) * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let lat1 = a.latitude * .pi / 180
        let lat2 = b.latitude * .pi / 180
        let x = dLon * cos((lat1 + lat2) / 2)
        return (dLat * dLat + x * x).squareRoot() * R
    }

    private static func move(from: Coordinate, bearing: Double, distance: Double) -> Coordinate {
        let R = 6371000.0
        let lat1 = from.latitude * .pi / 180
        let lon1 = from.longitude * .pi / 180
        let brng = bearing * .pi / 180
        let d = distance / R
        let lat2 = asin(sin(lat1) * cos(d) + cos(lat1) * sin(d) * cos(brng))
        let lon2 = lon1 + atan2(sin(brng) * sin(d) * cos(lat1), cos(d) - sin(lat1) * sin(lat2))
        return Coordinate(latitude: lat2 * 180 / .pi, longitude: lon2 * 180 / .pi)
    }

    private static func bearing(from a: Coordinate, to b: Coordinate) -> Double {
        let phi1 = a.latitude * .pi / 180
        let phi2 = b.latitude * .pi / 180
        let dLambda = (b.longitude - a.longitude) * .pi / 180
        let y = sin(dLambda) * cos(phi2)
        let x = cos(phi1) * sin(phi2) - sin(phi1) * cos(phi2) * cos(dLambda)
        return normalizeDegrees(atan2(y, x) * 180 / .pi)
    }

    private static func normalizeDegrees(_ d: Double) -> Double {
        var r = d.truncatingRemainder(dividingBy: 360)
        if r < 0 { r += 360 }
        return r
    }
}

private struct SplitMix64: RandomNumberGenerator, Sendable {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}