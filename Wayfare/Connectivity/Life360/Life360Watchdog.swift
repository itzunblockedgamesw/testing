import Foundation
import Observation

@MainActor
@Observable
final class Life360Watchdog {
    static let shared = Life360Watchdog()

    private(set) var circles: [Life360Circle] = []
    private(set) var members: [Life360Member] = []
    private(set) var lastError: String?
    private(set) var lastPoll: Date?
    private(set) var isRunning = false

    var circleID: String?
    var selectedMemberID: String?

    var pollInterval: TimeInterval = 30

    var selectedMember: Life360Member? {
        guard let selectedMemberID else {
            return nil
        }

        return members.first {
            $0.id == selectedMemberID
        }
    }

    @ObservationIgnored
    private var task: Task<Void, Never>?

    private init() {}

    func start() {
        stop()

        guard let token = KeychainTokenStore.load(),
              !token.isEmpty else {
            lastError = "Save your Life360 token first."
            return
        }

        isRunning = true

        task = Task { [weak self] in
            while let self, !Task.isCancelled {
                await self.pollOnce()

                do {
                    try await Task.sleep(
                        for: .seconds(
                            max(15, min(300, self.pollInterval))
                        )
                    )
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
        guard let token = KeychainTokenStore.load(),
              !token.isEmpty else {
            lastError = "No saved Life360 token."
            return
        }

        let client = Life360Client(token: token)

        do {
            if circles.isEmpty {
                circles = try await client.circles()
            }

            if circleID == nil ||
                !circles.contains(where: { $0.id == circleID }) {
                circleID = circles.first?.id
                selectedMemberID = nil
            }

            guard let circleID else {
                members = []
                lastError = "No Life360 circles were returned."
                return
            }

            let updatedMembers = try await client.members(
                circleID: circleID
            )

            members = updatedMembers

            if let selectedMemberID,
               !updatedMembers.contains(
                    where: { $0.id == selectedMemberID }
               ) {
                self.selectedMemberID = nil
            }

            if self.selectedMemberID == nil {
                self.selectedMemberID = updatedMembers.first?.id
            }

            lastPoll = Date()
            lastError = nil

        } catch {
            lastError = error.localizedDescription
        }
    }

    func selectCircle(_ id: String) {
        guard circleID != id else {
            return
        }

        circleID = id
        selectedMemberID = nil
        members = []
        lastPoll = nil
    }
}
