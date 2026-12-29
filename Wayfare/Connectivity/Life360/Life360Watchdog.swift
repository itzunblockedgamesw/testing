import Foundation
import Observation

/// Read-only polling of Life360 account data for the in-app diagnostics screen.
/// This does not interact with Wayfare's location simulation.
@MainActor
@Observable
final class Life360Watchdog {
    static let shared = Life360Watchdog()

    private(set) var circles: [Life360Circle] = []
    private(set) var members: [Life360Member] = []
    private(set) var lastError: String?
    private(set) var lastPoll: Date?
    private(set) var isRunning = false
    private(set) var intervalSeconds: TimeInterval = 30

    var circleID: String?
    var selectedMemberID: String?
    var pollInterval: TimeInterval = 30 {
        didSet { intervalSeconds = max(15, min(300, pollInterval)) }
    }

    var selectedMember: Life360Member? {
        guard let selectedMemberID else { return nil }
        return members.first { $0.id == selectedMemberID }
    }

    @ObservationIgnored private var task: Task<Void, Never>?

    private init() {}

    func start() {
        stop()
        guard let token = KeychainTokenStore.load(), !token.isEmpty else {
            lastError = "Save your Life360 authentication token first."
            return
        }

        isRunning = true
        task = Task { [weak self] in
            while let self, !Task.isCancelled {
                await self.pollOnce()
                do {
                    try await Task.sleep(for: .seconds(self.intervalSeconds))
                } catch {
                    break
                }
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        isRunning = false
    }

    func pollOnce() async {
        guard let token = KeychainTokenStore.load(), !token.isEmpty else {
            lastError = "No token configured. Save your Life360 authentication token first."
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
                lastError = "No circles were returned for this account."
                return
            }

            let updatedMembers = try await client.members(circleID: circleID)
            members = updatedMembers

            // Never silently select the first person in a circle. The user must
            // explicitly choose which member they intend to inspect.
            if let selectedMemberID,
               !updatedMembers.contains(where: { $0.id == selectedMemberID }) {
                self.selectedMemberID = nil
            }

            lastPoll = Date()
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    func selectCircle(_ id: String) {
        guard circleID != id else { return }
        circleID = id
        selectedMemberID = nil
        members = []
        lastPoll = nil
    }
}
