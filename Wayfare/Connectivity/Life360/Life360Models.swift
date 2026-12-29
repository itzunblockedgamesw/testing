import Foundation

struct Life360Circle: Codable, Identifiable, Hashable {
    let id: String
    let name: String
}

struct Life360MemberLocation: Hashable {
    let latitude: String?
    let longitude: String?
    let accuracy: String?
    let speed: String?
    let battery: String?
    let charge: String?
    let timestamp: String?
    let isDriving: String?
    let inTransit: String?
    let moveType: String?
    let userActivity: String?

    init(_ json: [String: Any]?) {
        let data = json ?? [:]

        latitude = Self.value(data, ["latitude", "lat"])
        longitude = Self.value(data, ["longitude", "lon", "lng"])
        accuracy = Self.value(data, ["accuracy"])
        speed = Self.value(data, ["speed"])
        battery = Self.value(data, ["battery"])
        charge = Self.value(data, ["charge"])
        timestamp = Self.value(data, ["timestamp", "updatedAt"])
        isDriving = Self.value(data, ["isDriving", "driving"])
        inTransit = Self.value(data, ["inTransit"])
        moveType = Self.value(data, ["moveType"])
        userActivity = Self.value(data, ["userActivity", "activity"])
    }

    private static func value(
        _ data: [String: Any],
        _ keys: [String]
    ) -> String? {
        for key in keys {
            if let value = data[key], !(value is NSNull) {
                return String(describing: value)
            }
        }

        return nil
    }
}

struct Life360Movement: Hashable {
    let movingStatus: String?
    let distance: String?

    init(_ json: [String: Any]?) {
        let data = json ?? [:]

        movingStatus = Self.value(
            data,
            ["movingStatus", "status"]
        )

        distance = Self.value(
            data,
            ["distance"]
        )
    }

    private static func value(
        _ data: [String: Any],
        _ keys: [String]
    ) -> String? {
        for key in keys {
            if let value = data[key], !(value is NSNull) {
                return String(describing: value)
            }
        }

        return nil
    }
}

struct Life360Member: Identifiable, Hashable {
    let id: String
    let firstName: String?
    let lastName: String?
    let location: Life360MemberLocation?
    let movement: Life360Movement?

    var displayName: String {
        [firstName, lastName]
            .compactMap { $0 }
            .joined(separator: " ")
    }

    var lat: Double? {
        location?.latitude.flatMap(Double.init)
    }

    var lon: Double? {
        location?.longitude.flatMap(Double.init)
    }

    var isDriving: Bool {
        location?.isDriving?.lowercased() == "true"
    }

    var activity: String {
        location?.userActivity ?? "unknown"
    }

    var movingStatus: String {
        movement?.movingStatus ?? "unknown"
    }

    init(
        profile: [String: Any],
        details: [String: Any]?
    ) {
        let detailRoot = details ?? [:]

        let detailMember =
            detailRoot["member"] as? [String: Any]
            ?? detailRoot

        id = Self.string(
            profile["id"]
        ) ?? Self.string(detailMember["id"]) ?? ""

        firstName =
            Self.string(profile["firstName"])
            ?? Self.string(detailMember["firstName"])

        lastName =
            Self.string(profile["lastName"])
            ?? Self.string(detailMember["lastName"])

        let locationData =
            detailMember["location"] as? [String: Any]
            ?? detailMember["currentLocation"] as? [String: Any]
            ?? detailRoot["location"] as? [String: Any]

        let movementData =
            detailMember["movement"] as? [String: Any]
            ?? detailRoot["movement"] as? [String: Any]

        location = locationData.map {
            Life360MemberLocation($0)
        }

        movement = movementData.map {
            Life360Movement($0)
        }
    }

    private static func string(_ value: Any?) -> String? {
        guard let value, !(value is NSNull) else {
            return nil
        }

        return String(describing: value)
    }
}
