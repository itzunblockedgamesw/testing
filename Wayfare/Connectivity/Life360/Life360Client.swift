
import Foundation
import Observation

@MainActor
@Observable
final class Life360DiagnosticsStore {
    static let shared = Life360DiagnosticsStore()

    var messages: [String] = []
    var lastUpdated: Date?

    func clear() {
        messages = []
        lastUpdated = nil
    }

    func add(_ message: String) {
        messages.append(message)
        lastUpdated = Date()

        if messages.count > 100 {
            messages.removeFirst(messages.count - 100)
        }
    }
}

struct Life360Client {
    static let baseURL = URL(
        string: "https://api-cloudfront.life360.com"
    )!

    let token: String
    private let session: URLSession

    init(token: String, session: URLSession = .shared) {
        self.token = token
        self.session = session
    }

    private func request(_ path: String) -> URLRequest {
        var req = URLRequest(
            url: Self.baseURL.appendingPathComponent(path)
        )

        req.httpMethod = "GET"
        req.setValue(
            "Bearer \(token)",
            forHTTPHeaderField: "Authorization"
        )
        req.setValue(
            "LIFE360_AUTH_TOKEN=\(token)",
            forHTTPHeaderField: "Cookie"
        )
        req.setValue(
            "application/json",
            forHTTPHeaderField: "Accept"
        )
        req.setValue(
            "Life360/24.3.0 (iPhone; iOS 17.0; Scale/3.00)",
            forHTTPHeaderField: "User-Agent"
        )
        req.timeoutInterval = 30

        return req
    }

    func circles() async throws -> [Life360Circle] {
        let (data, response) = try await session.data(
            for: request("/v4/circles")
        )

        try Self.check(response, data: data)

        return try JSONDecoder()
            .decode(Life360CirclesResponse.self, from: data)
            .circles
    }

    @MainActor
    func members(circleID: String) async throws -> [Life360Member] {
        let diagnostics = Life360DiagnosticsStore.shared

        diagnostics.clear()
        diagnostics.add("Starting Life360 member request...")
        diagnostics.add("Request completed. Checking response...")

        let path = "/v4/circles/\(circleID)/members"

        let (data, response) = try await session.data(
            for: request(path)
        )

        try Self.check(response, data: data)

        diagnostics.add("HTTP response successful.")
        diagnostics.add("Response size: \(data.count) bytes.")

        guard let root = try JSONSerialization.jsonObject(
            with: data
        ) as? [String: Any] else {
            diagnostics.add("ERROR: Response is not a JSON dictionary.")
            throw Life360Error.invalidJSON
        }

        diagnostics.add(
            "Top-level fields: " +
            root.keys.sorted().joined(separator: ", ")
        )

        guard let memberList = root["members"] as? [[String: Any]] else {
            diagnostics.add(
                "ERROR: No members array found in the response."
            )

            throw Life360Error.invalidJSON
        }

        diagnostics.add(
            "Members returned: \(memberList.count)"
        )

        for (index, member) in memberList.enumerated() {
            diagnostics.add("--- Member \(index + 1) ---")

            diagnostics.add(
                "Member fields: " +
                member.keys.sorted().joined(separator: ", ")
            )

            if let location = member["location"] as? [String: Any] {
                diagnostics.add("Location object: PRESENT")

                diagnostics.add(
                    "Location fields: " +
                    location.keys.sorted().joined(separator: ", ")
                )
            } else {
                diagnostics.add("Location object: MISSING")
            }

            if let movement = member["movement"] as? [String: Any] {
                diagnostics.add("Movement object: PRESENT")

                diagnostics.add(
                    "Movement fields: " +
                    movement.keys.sorted().joined(separator: ", ")
                )
            } else {
                diagnostics.add("Movement object: MISSING")
            }
        }

        do {
            let decoded = try JSONDecoder().decode(
                Life360MembersResponse.self,
                from: data
            )

            diagnostics.add(
                "Successfully decoded \(decoded.members.count) members."
            )

            return decoded.members
        } catch {
            diagnostics.add(
                "DECODING ERROR: \(error.localizedDescription)"
            )

            throw error
        }
    }

    private static func check(
        _ response: URLResponse,
        data: Data
    ) throws {
        guard let http = response as? HTTPURLResponse else {
            throw Life360Error.badResponse
        }

        if http.statusCode == 429 {
            let retry = http.value(
                forHTTPHeaderField: "Retry-After"
            ).flatMap(Int.init) ?? 60

            throw Life360Error.rateLimited(
                retryAfter: retry
            )
        }

        guard (200..<300).contains(http.statusCode) else {
            throw Life360Error.http(
                status: http.statusCode,
                body: "Life360 request failed."
            )
        }
    }
}

enum Life360Error: Error, LocalizedError {
    case badResponse
    case invalidJSON
    case http(status: Int, body: String)
    case rateLimited(retryAfter: Int)

    var errorDescription: String? {
        switch self {
        case .badResponse:
            return "Bad HTTP response."

        case .invalidJSON:
            return "Life360 returned an unexpected JSON response."

        case .http(let status, _):
            return "Life360 HTTP error: \(status)."

        case .rateLimited(let retry):
            return "Rate limited. Retry after \(retry) seconds."
        }
    }
}
