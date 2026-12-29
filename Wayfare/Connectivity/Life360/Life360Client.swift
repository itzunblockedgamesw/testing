
import Foundation
import Observation

@MainActor
@Observable
final class Life360DiagnosticsStore {
    static let shared = Life360DiagnosticsStore()

    var messages: [String] = []
    var lastUpdated: Date?

    func clear() {
        messages.removeAll()
        lastUpdated = nil
    }

    func add(_ message: String) {
        messages.append(message)
        lastUpdated = Date()

        if messages.count > 150 {
            messages.removeFirst(messages.count - 150)
        }
    }
}

struct Life360Client {
    private static let baseURL = URL(
        string: "https://api-cloudfront.life360.com"
    )!

    let token: String
    private let session: URLSession

    init(
        token: String,
        session: URLSession = .shared
    ) {
        self.token = token
        self.session = session
    }

    private func makeRequest(
        path: String
    ) -> URLRequest {
        let url = URL(
            string: Self.baseURL.absoluteString + "/" + path
        )!

        var request = URLRequest(url: url)

        request.httpMethod = "GET"

        request.setValue(
            "Bearer \(token)",
            forHTTPHeaderField: "Authorization"
        )

        request.setValue(
            "application/json",
            forHTTPHeaderField: "Accept"
        )

        request.setValue(
            "no-cache",
            forHTTPHeaderField: "Cache-Control"
        )

        request.setValue(
            "Life360/24.3.0 (iPhone; iOS 17.0; Scale/3.00)",
            forHTTPHeaderField: "User-Agent"
        )

        request.timeoutInterval = 30

        return request
    }

    private func getJSON(
        path: String
    ) async throws -> [String: Any] {
        let request = makeRequest(path: path)

        let (data, response) = try await session.data(
            for: request
        )

        guard let http = response as? HTTPURLResponse else {
            throw Life360Error.badResponse
        }

        guard (200..<300).contains(http.statusCode) else {
            throw Life360Error.http(http.statusCode)
        }

        guard let json = try JSONSerialization.jsonObject(
            with: data
        ) as? [String: Any] else {
            throw Life360Error.invalidJSON
        }

        return json
    }

    func circles() async throws -> [Life360Circle] {
        let json = try await getJSON(
            path: "v4/circles"
        )

        guard let values = json["circles"] as? [[String: Any]] else {
            throw Life360Error.invalidJSON
        }

        return values.compactMap { value in
            guard
                let id = value["id"] as? String,
                let name = value["name"] as? String
            else {
                return nil
            }

            return Life360Circle(
                id: id,
                name: name
            )
        }
    }

    @MainActor
    func members(
        circleID: String
    ) async throws -> [Life360Member] {
        let diagnostics = Life360DiagnosticsStore.shared

        diagnostics.clear()
        diagnostics.add("Starting Life360 member-list request.")

        let listPath =
            "v4/circles/\(circleID)/members"

        let listJSON = try await getJSON(
            path: listPath
        )

        guard let profiles = listJSON["members"] as? [[String: Any]] else {
            diagnostics.add("ERROR: No members array returned.")
            throw Life360Error.invalidJSON
        }

        diagnostics.add("Member list request successful.")
        diagnostics.add("Profiles returned: \(profiles.count)")
        diagnostics.add("Starting individual member-details requests.")

        var results: [Life360Member] = []

        for (index, profile) in profiles.enumerated() {
            guard let memberID = profile["id"] as? String else {
                diagnostics.add(
                    "Member \(index + 1): Missing member ID."
                )
                continue
            }

            diagnostics.add(
                "Checking member \(index + 1) of \(profiles.count)."
            )

            let detailPath =
                "v3/circles/\(circleID)/members/\(memberID)"

            var details: [String: Any]?

            do {
                let response = try await getJSON(
                    path: detailPath
                )

                details = response

                let detailMember =
                    response["member"] as? [String: Any]
                    ?? response

                diagnostics.add(
                    "Member \(index + 1): Details request successful."
                )

                diagnostics.add(
                    "Detail fields: " +
                    detailMember.keys.sorted().joined(separator: ", ")
                )

                if let location =
                    detailMember["location"] as? [String: Any] {
                    diagnostics.add(
                        "Location fields: " +
                        location.keys.sorted().joined(separator: ", ")
                    )
                } else {
                    diagnostics.add(
                        "Location object: Not found in detail response."
                    )
                }

                if let movement =
                    detailMember["movement"] as? [String: Any] {
                    diagnostics.add(
                        "Movement fields: " +
                        movement.keys.sorted().joined(separator: ", ")
                    )
                } else {
                    diagnostics.add(
                        "Movement object: Not found in detail response."
                    )
                }

            } catch {
                diagnostics.add(
                    "Member \(index + 1): Details request failed: " +
                    error.localizedDescription
                )
            }

            results.append(
                Life360Member(
                    profile: profile,
                    details: details
                )
            )
        }

        diagnostics.add(
            "Finished checking \(results.count) members."
        )

        return results
    }
}

enum Life360Error: Error, LocalizedError {
    case badResponse
    case invalidJSON
    case http(Int)

    var errorDescription: String? {
        switch self {
        case .badResponse:
            return "Life360 returned an invalid HTTP response."

        case .invalidJSON:
            return "Life360 returned an unexpected JSON response."

        case .http(let status):
            return "Life360 returned HTTP status \(status)."
        }
    }
}
