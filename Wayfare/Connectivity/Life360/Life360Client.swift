
import Foundation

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

    func members(circleID: String) async throws -> [Life360Member] {
        let path = "/v4/circles/\(circleID)/members"

        let (data, response) = try await session.data(
            for: request(path)
        )

        try Self.check(response, data: data)

        // Diagnostic logging: print field names only.
        // Never print tokens, names, IDs, or location values.
        if let root = try JSONSerialization.jsonObject(
            with: data
        ) as? [String: Any] {

            if let memberList = root["members"] as? [[String: Any]] {
                print("Life360: Members returned: \(memberList.count)")

                for (index, member) in memberList.enumerated() {
                    print(
                        "Life360: Member \(index) fields: " +
                        member.keys.sorted().joined(separator: ", ")
                    )

                    if let location = member["location"] as? [String: Any] {
                        print(
                            "Life360: Location fields: " +
                            location.keys.sorted().joined(separator: ", ")
                        )
                    } else {
                        print(
                            "Life360: Location object missing or not a dictionary"
                        )
                    }

                    if let movement = member["movement"] as? [String: Any] {
                        print(
                            "Life360: Movement fields: " +
                            movement.keys.sorted().joined(separator: ", ")
                        )
                    } else {
                        print(
                            "Life360: Movement object missing or not a dictionary"
                        )
                    }
                }
            } else {
                print(
                    "Life360: Response does not contain a members array."
                )
            }
        } else {
            print(
                "Life360: Response is not a JSON dictionary."
            )
        }

        return try JSONDecoder()
            .decode(Life360MembersResponse.self, from: data)
            .members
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
            // Avoid exposing authentication or personal data in errors.
            throw Life360Error.http(
                status: http.statusCode,
                body: "Life360 request failed."
            )
        }
    }
}

enum Life360Error: Error, LocalizedError {
    case badResponse
    case http(status: Int, body: String)
    case rateLimited(retryAfter: Int)

    var errorDescription: String? {
        switch self {
        case .badResponse:
            return "Bad HTTP response."

        case .http(let status, _):
            return "Life360 HTTP error: \(status)."

        case .rateLimited(let retry):
            return "Rate limited. Retry after \(retry) seconds."
        }
    }
}
