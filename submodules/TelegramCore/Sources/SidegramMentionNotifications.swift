import Foundation
import Postbox

public struct SidegramMentionNotifications: Codable {
    public var isEnabled = false
    public var exceptions: [Int64: String] = [:]

    public init() {}

    private static func url(containerPath: String, accountId: PeerId) -> URL {
        URL(fileURLWithPath: containerPath, isDirectory: true)
            .appendingPathComponent("sidegram-mention-notifications-\(accountId.toInt64()).json")
    }

    public static func load(containerPath: String, accountId: PeerId) -> Self {
        guard let data = try? Data(contentsOf: url(containerPath: containerPath, accountId: accountId)) else {
            return Self()
        }
        return (try? JSONDecoder().decode(Self.self, from: data)) ?? Self()
    }

    public func save(containerPath: String, accountId: PeerId) throws {
        try JSONEncoder().encode(self).write(to: Self.url(containerPath: containerPath, accountId: accountId), options: .atomic)
    }

    public func applies(to peerId: PeerId) -> Bool {
        self.isEnabled && peerId.namespace != Namespaces.Peer.SecretChat && self.exceptions[peerId.toInt64()] == nil
    }

    public func suppresses(_ message: Message, account: TelegramUser) -> Bool {
        guard self.applies(to: message.id.peerId), message.flags.contains(.Incoming),
              let entities = message.textEntitiesAttribute?.entities else { return false }
        let usernames = Set((account.usernames.filter { $0.flags.contains(.isActive) }.map(\.username)
            + [account.username].compactMap { $0 }).filter { !$0.isEmpty }.map { "@" + $0.lowercased() })
        guard !usernames.isEmpty else { return false }
        let text = message.text as NSString
        return entities.contains { entity in
            guard case .Mention = entity.type,
                  entity.range.lowerBound >= 0, entity.range.upperBound <= text.length else { return false }
            return usernames.contains(text.substring(with: NSRange(location: entity.range.lowerBound, length: entity.range.count)).lowercased())
        }
    }
}
