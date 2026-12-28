//
//  NearbyMessage.swift
//  Find The Imposter
//

import Foundation

/// Sent from a joining phone to the host
enum GuestMessage: Codable, Equatable {
    /// `token` is a random secret that lets the same phone take its seat back after a dropped connection
    /// Never remove or rename a field here: a host has to read `hello` to see that the version differs
    /// `isReconnecting` is false when a player joins, and true when the phone comes back by itself
    case hello(version: Int, code: String, token: UUID, name: String, isReconnecting: Bool)
    /// Adds a player who shares this phone
    case addPlayer(name: String)
    /// Takes a player off this phone again
    case removePlayer(id: UUID)
    case sawCard(round: Int, playerID: UUID)
    case leave
}

/// Sent from the host to one joined phone
enum HostMessage: Codable, Equatable {
    case snapshot(NearbySnapshot)
    case rejected(NearbyRejection)
    /// The phone stays in the game, but the player it wanted to add does not fit
    case playerNotAdded(NearbyRejection)
    case removed
    case gameClosed
}

/// Why the host turned a phone or a player away
enum NearbyRejection: String, Codable, Equatable {
    case differentVersion
    case wrongCode
    case tooManyWrongCodes
    case invalidName
    case nameTaken
    case gameFull
    case noOpenSpot
    case roundInProgress

    var message: String {
        switch self {
        case .differentVersion:
            return "Both phones need the same version of Imposter Hunt. Update the app and try again."
        case .wrongCode:
            return "That code doesn't match. Check the code on the host's phone."
        case .tooManyWrongCodes:
            return "Too many wrong codes. Wait a minute and try again."
        case .invalidName:
            return "Enter a name of \(Constants.maxPlayerNameLength) characters or fewer"
        case .nameTaken:
            return "Another player already has that name"
        case .gameFull:
            return "This game already has \(Constants.maxPlayers) players"
        case .noOpenSpot:
            return "That spot is already taken"
        case .roundInProgress:
            return "A round is being played. Ask the host to go back to the lobby, then join."
        }
    }
}

enum NearbyProtocol {
    /// Raise this when a message changes in a way older versions cannot read
    static let version = 1
    static let codeLength = 4

    static func makeCode() -> String {
        (0..<codeLength).map { _ in String(Int.random(in: 0...9)) }.joined()
    }

    static func encode<Message: Encodable>(_ message: Message) -> Data? {
        try? JSONEncoder().encode(message)
    }

    static func decode<Message: Decodable>(_ type: Message.Type, from data: Data) -> Message? {
        try? JSONDecoder().decode(type, from: data)
    }
}

/// Splits a byte stream into messages. Each message is preceded by its length in four bytes.
struct NearbyFrameBuffer {
    static let maxMessageLength = 64 * 1024
    private static let headerLength = 4

    private var buffer = Data()

    static func frame(_ message: Data) -> Data {
        var framed = Data()
        let length = UInt32(message.count)
        for shift in stride(from: 24, through: 0, by: -8) {
            framed.append(UInt8(truncatingIfNeeded: length >> UInt32(shift)))
        }
        framed.append(message)
        return framed
    }

    /// Adds received bytes and returns every message that is now complete,
    /// or nil when the stream is not one of ours and the connection should be closed.
    mutating func append(_ data: Data) -> [Data]? {
        buffer.append(data)
        var messages: [Data] = []

        while buffer.count >= Self.headerLength {
            let length = buffer.prefix(Self.headerLength).reduce(0) { $0 << 8 | Int($1) }
            guard length <= Self.maxMessageLength else { return nil }
            guard buffer.count >= Self.headerLength + length else { break }
            messages.append(Data(buffer.dropFirst(Self.headerLength).prefix(length)))
            buffer = Data(buffer.dropFirst(Self.headerLength + length))
        }
        return messages
    }
}
