import Foundation
import Observation
import UserNotifications
import WayfareCore

@MainActor
@Observable
final class Life360Watchdog {
    static let shared = Life360Watchdog()

    private(set) var circles: [Life360Circle] = []
    private(set) var members: [Life360Member] = []
    private(set) var lastError: String?
    private(set) var lastPoll: Date?
    private(set) var isRunning = false

    var circleID: String? = UserDefaults.standard.string(forKey: "life360.circleID") {
        didSet { UserDefaults.standard.set(circleID, forKey: "life360.circleID") }
    }
    /// Pick yourself. Nothing is compared until you do.
    var selectedMemberID: String? = UserDefaults.standard.string(forKey: "life360.memberID") {
        didSet {
            UserDefaults.standard.set(selectedMemberID, forKey: "life360.memberID")
            resetComparison()
        }
    }

    /// Set by the app: the spoofed point, or nil when not spoofing.
    @ObservationIgnored var spoofed: (@MainActor () -> Coordinate?)?
    @ObservationIgnored private var lastTarget: Coordinate?
    @ObservationIgnored private var misses = 0
    @ObservationIgnored private var matches = 0
    @ObservationIgnored private var alerted = false

    var pollInterval: TimeInterval = 30

    var selectedMember: Life360Member? {
        guard let selectedMemberID else { return nil }
        return members.first { $0.id == selectedMemberID }
    }

    @ObservationIgnored
    private var task: Task<Void, Never>?

    private init() {}

    func start() {
        stop()

        guard let token = KeychainTokenStore.load(), !token.isEmpty else {
            lastError = "Save your Life360 token first."
            return
        }

        isRunning = true

        task = Task { [weak self] in
            while let self, !Task.isCancelled {
                await self.pollOnce()
                do {
                    try await Task.sleep(for: .seconds(max(15, min(300, self.pollInterval))))
                } catch {
                    break
                }
            }
            self?.isRunning = false
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        isRunning = false
    }

    func pollOnce() async {
        guard let token = KeychainTokenStore.load(), !token.isEmpty else {
            lastError = "No saved Life360 token."
            return
        }

        let client = Life360Client(token: token)

        do {
            if circles.isEmpty {
                circles = try await client.circles()
            }

            if circleID == nil || !circles.contains(where: { $0.id == circleID }) {
                circleID = circles.first?.id
                selectedMemberID = nil
            }

            guard let circleID else {
                members = []
                lastError = "No Life360 circles were returned."
                return
            }

            let updatedMembers = try await client.members(circleID: circleID)
            members = updatedMembers

            if let selectedMemberID,
               !updatedMembers.contains(where: { $0.id == selectedMemberID }) {
                self.selectedMemberID = nil
            }

            lastPoll = Date()
            lastError = nil
            compare()

        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Alerts after two checks in a row where Life360 is away from the spoofed point.
    private func compare() {
        guard let target = spoofed?() else {
            resetComparison()
            return
        }
        guard let member = selectedMember, let lat = member.lat, let lon = member.lon else { return }
        // Life360 lags behind, so allow much more room while you're moving.
        let moving = lastTarget.map { Geodesy.distance($0, target) > 50 } ?? false
        lastTarget = target
        let limit: Double = moving ? 1000 : 150
        let gap = Geodesy.distance(target, Coordinate(latitude: lat, longitude: lon))

        if gap > limit {
            misses += 1
            matches = 0
        } else {
            matches += 1
            misses = 0
        }
        if !alerted, misses >= 2 {
            alerted = true
            Self.alert("Life360 isn’t showing your spoofed location. It is \(Int(gap)) m away.")
        } else if alerted, matches >= 2 {
            alerted = false
            Self.alert("Life360 matches your spoofed location again.")
        }
    }

    private func resetComparison() {
        lastTarget = nil
        misses = 0
        matches = 0
        alerted = false
    }

    private static func alert(_ body: String) {
        let content = UNMutableNotificationContent()
        content.title = "wayfare"
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "life360", content: content, trigger: nil), withCompletionHandler: nil)
    }

    func selectCircle(_ id: String) {
        guard circleID != id else { return }
        circleID = id
        selectedMemberID = nil
        members = []
        lastPoll = nil
    }
}
