import Foundation

struct Remote: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let type: RemoteType
    let isActive: Bool
    let lastSeenAt: String?
    let createdAt: String?

    enum CodingKeys: String, CodingKey {
        case id = "device_id"
        case name, type
        case isActive = "is_active"
        case lastSeenAt = "last_seen_at"
        case createdAt = "created_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        type = try container.decode(RemoteType.self, forKey: .type)
        isActive = try container.decodeIfPresent(Bool.self, forKey: .isActive) ?? false
        lastSeenAt = try container.decodeIfPresent(String.self, forKey: .lastSeenAt)
        createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt)
    }
}

enum RemoteType: String, Codable {
    case macos = "macos"
    case ios = "ios"
    case web = "web"
    case android = "android"

    var icon: String {
        switch self {
        case .macos: return "laptopcomputer"
        case .ios: return "iphone"
        case .web: return "globe"
        case .android: return "candybarphone"  // "smartphone" is not a valid SF Symbol
        }
    }
}

struct RemoteResponse: Codable {
    let data: [Remote]
}

struct SingleRemoteResponse: Codable {
    let data: Remote
}

struct RegisterRemoteRequest: Codable {
    let deviceId: String
    let name: String
    let type: RemoteType
    let pushToken: String?

    enum CodingKeys: String, CodingKey {
        case deviceId = "device_id"
        case name, type
        case pushToken = "push_token"
    }
}

struct RemoteCommand: Codable {
    let command: CommandType
    let payload: CommandPayload?

    enum CommandType: String, Codable {
        case play
        case pause
        case next
        case previous
        case seek
        case volume
        case playSong = "play_song"
    }

    struct CommandPayload: Codable {
        let songId: String?
        let position: Double?
        let volume: Float?

        enum CodingKeys: String, CodingKey {
            case songId = "song_id"
            case position
            case volume
        }
    }
}

struct SendRemoteCommandRequest: Codable {
    let targetDeviceId: String
    let command: String
    let payload: [String: AnyCodableValue]?

    enum CodingKeys: String, CodingKey {
        case targetDeviceId = "target_device_id"
        case command
        case payload
    }
}

// Helper for encoding mixed-type payload
struct AnyCodableValue: Codable {
    let value: Any

    init(_ value: Any) {
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let intValue = try? container.decode(Int.self) {
            value = intValue
        } else if let doubleValue = try? container.decode(Double.self) {
            value = doubleValue
        } else if let stringValue = try? container.decode(String.self) {
            value = stringValue
        } else if let boolValue = try? container.decode(Bool.self) {
            value = boolValue
        } else {
            throw DecodingError.typeMismatch(
                Any.self,
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "AnyCodableValue: unsupported JSON type (expected Int, Double, String, or Bool)"
                )
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        if let intValue = value as? Int {
            try container.encode(intValue)
        } else if let doubleValue = value as? Double {
            try container.encode(doubleValue)
        } else if let floatValue = value as? Float {
            try container.encode(Double(floatValue))
        } else if let stringValue = value as? String {
            try container.encode(stringValue)
        } else if let boolValue = value as? Bool {
            try container.encode(boolValue)
        } else {
            throw EncodingError.invalidValue(
                value,
                EncodingError.Context(
                    codingPath: encoder.codingPath,
                    debugDescription: "AnyCodableValue cannot encode value of type \(type(of: value))"
                )
            )
        }
    }
}
