import Foundation
import ImageIO
import Postbox
import SwiftSignalKit

public enum SidegramMessageArchiveOption: String {
    case saveDeleted, showDeleted, showOriginal, strikeOriginal, hideOwnDeleted, hideBotDeleted
    case hideOwnOriginal, hideBotOriginal, sendOnReturn, summarize, keepChatOpen

    public var enabled: Bool {
        get {
            UserDefaults.standard.object(forKey: "Sidegram.MessageArchive." + self.rawValue) as? Bool
                ?? ([Self.strikeOriginal, .hideOwnDeleted, .hideBotDeleted, .hideOwnOriginal, .hideBotOriginal].contains(self))
        }
        nonmutating set {
            UserDefaults.standard.set(newValue, forKey: "Sidegram.MessageArchive." + self.rawValue)
            SidegramMessageArchive.notifyChanged()
        }
    }
}

public enum SidegramMessageArchive {
    public enum Kind: String, Codable {
        case deleted, edited
    }

    public struct Entry: Codable {
        public let kind: Kind
        public let chatId: Int64
        public let namespace: Int32
        public let messageId: Int32
        public let timestamp: Int32
        public let text: String
        public let isOwn: Bool
        public let isBot: Bool
        public let threadId: Int64?
        public let authorId: Int64?
        public let sticker: TelegramMediaFile?
        public let entities: [MessageTextEntity]?
        public let emojiFiles: [TelegramMediaFile]?
        fileprivate let authorData: Data?

        public var archivedAuthor: Peer? {
            guard let authorData else { return nil }
            return PostboxDecoder(buffer: MemoryBuffer(data: authorData)).decodeRootObject() as? Peer
        }
    }

    private static let changes = ValuePipe<Void>()

    public static var updates: Signal<Void, NoError> {
        return .single(()) |> then(self.changes.signal())
    }

    fileprivate static func notifyChanged() {
        self.changes.putNext(())
    }

    private static let lock = NSLock()
    private static var loaded: [Int64: [Entry]] = [:]
    private static var recentDeletes: [Int64: [Entry]] = [:]
    public static let deletedMessageNamespace: Int32 = -103

    public static var opacity: Int {
        get {
            let value = UserDefaults.standard.object(forKey: "Sidegram.MessageArchive.Opacity") as? Int ?? 45
            return min(100, max(10, value))
        }
        set {
            UserDefaults.standard.set(min(100, max(10, newValue)), forKey: "Sidegram.MessageArchive.Opacity")
            self.notifyChanged()
        }
    }

    public static func history(accountId: PeerId) -> [Entry] {
        self.lock.lock()
        defer { self.lock.unlock() }
        let id = accountId.toInt64()
        return self.read(id) + (self.recentDeletes[id] ?? [])
    }

    private static func file(_ id: Int64) throws -> URL {
        let directory = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return directory.appendingPathComponent("SidegramMessageArchive-\(id).json")
    }

    private static func read(_ id: Int64) -> [Entry] {
        if let entries = self.loaded[id] { return entries }
        let entries = (try? JSONDecoder().decode([Entry].self, from: Data(contentsOf: self.file(id)))) ?? []
        self.loaded[id] = entries
        return entries
    }

    public static func entries(accountId: PeerId) -> [Entry] {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.read(accountId.toInt64())
    }

    private static var displayedOriginals: [PeerId: Set<MessageId>] = [:]

    public static func isShowingOriginal(_ id: MessageId, accountId: PeerId) -> Bool {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.displayedOriginals[accountId]?.contains(id) == true
    }

    public static func displayedOriginalIds(accountId: PeerId) -> Set<MessageId> {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.displayedOriginals[accountId] ?? []
    }

    public static func setShowingOriginal(_ enabled: Bool, for id: MessageId, accountId: PeerId) {
        self.lock.lock()
        if enabled {
            self.displayedOriginals[accountId, default: []].insert(id)
        } else {
            self.displayedOriginals[accountId]?.remove(id)
        }
        self.lock.unlock()
        self.notifyChanged()
    }

    public static func originals(peerId: PeerId, accountId: PeerId) -> [MessageId: String] {
        guard SidegramMessageArchiveOption.showOriginal.enabled else { return [:] }
        let chatId = peerId.toInt64()
        let hideOwn = SidegramMessageArchiveOption.hideOwnOriginal.enabled
        let hideBots = SidegramMessageArchiveOption.hideBotOriginal.enabled
        var texts: [MessageId: String] = [:]
        for entry in self.entries(accountId: accountId)
        where entry.kind == .edited && entry.chatId == chatId && !(entry.isOwn && hideOwn) && !(entry.isBot && hideBots) {
            let id = MessageId(peerId: peerId, namespace: entry.namespace, id: entry.messageId)
            if texts[id] == nil {
                texts[id] = entry.text
            }
        }
        return texts
    }

    public static func original(for id: MessageId, accountId: PeerId) -> Entry? {
        guard SidegramMessageArchiveOption.showOriginal.enabled else { return nil }
        return self.entries(accountId: accountId).first {
            $0.kind == .edited && $0.chatId == id.peerId.toInt64() && $0.namespace == id.namespace && $0.messageId == id.id
                && !($0.isOwn && SidegramMessageArchiveOption.hideOwnOriginal.enabled)
                && !($0.isBot && SidegramMessageArchiveOption.hideBotOriginal.enabled)
        }
    }

    public static func clear(_ kind: Kind, accountId: PeerId) throws {
        self.lock.lock()
        defer {
            self.lock.unlock()
            self.notifyChanged()
        }
        let id = accountId.toInt64()
        let entries = self.read(id).filter { $0.kind != kind }
        try JSONEncoder().encode(entries).write(to: self.file(id), options: [.atomic, .completeFileProtection])
        self.loaded[id] = entries
        if kind == .deleted { self.recentDeletes[id] = nil }
        if kind == .edited { self.displayedOriginals[accountId] = nil }
    }

    public static func entry(for message: Message, kind: Kind, accountId: PeerId) -> Entry? {
        guard message.id.peerId.namespace != Namespaces.Peer.SecretChat,
              message.id.namespace == Namespaces.Message.Cloud,
              message.minAutoremoveOrClearTimeout == nil,
              !message.isCopyProtected(),
              message.adAttribute == nil else { return nil }

        let sticker = kind == .deleted ? message.media.compactMap { $0 as? TelegramMediaFile }.first(where: { $0.isSticker }) : nil
        let text = sticker == nil ? message.text : ""
        guard sticker != nil || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }

        let authorData: Data?
        if kind == .deleted && message.id.peerId.isGroupOrChannel, let author = message.author {
            let encoder = PostboxEncoder()
            encoder.encodeRootObject(author)
            authorData = encoder.makeData()
        } else {
            authorData = nil
        }

        let entities = sticker == nil && kind == .deleted
            ? message.attributes.compactMap { ($0 as? TextEntitiesMessageAttribute)?.entities }.first : nil
        let emojiFiles = entities?.compactMap { entity -> TelegramMediaFile? in
            guard case let .CustomEmoji(_, fileId) = entity.type else { return nil }
            let id = MediaId(namespace: Namespaces.Media.CloudFile, id: fileId)
            return message.associatedMedia[id] as? TelegramMediaFile
        }
        return Entry(kind: kind, chatId: message.id.peerId.toInt64(), namespace: message.id.namespace, messageId: message.id.id, timestamp: message.timestamp, text: text, isOwn: !message.effectivelyIncoming(accountId), isBot: (message.author as? TelegramUser)?.botInfo != nil, threadId: message.threadId, authorId: message.author?.id.toInt64(), sticker: sticker, entities: entities, emojiFiles: emojiFiles, authorData: authorData)
    }

    public static func stickerReference(_ file: TelegramMediaFile, in message: Message) -> FileMediaReference {
        guard message.id.namespace == self.deletedMessageNamespace else {
            return .message(message: MessageReference(message), media: file)
        }
        for attribute in file.attributes {
            if case let .Sticker(_, pack?, _) = attribute {
                return .stickerPack(stickerPack: pack, media: file)
            }
        }
        return .standalone(media: file)
    }

    static func record(_ newEntries: [Entry], accountId: PeerId) {
        guard !newEntries.isEmpty else { return }
        self.lock.lock()
        defer {
            self.lock.unlock()
            self.notifyChanged()
        }
        let id = accountId.toInt64()
        let persistDeleted = SidegramMessageArchiveOption.saveDeleted.enabled
        if !persistDeleted {
            let recent = (self.recentDeletes[id] ?? []) + newEntries.filter { $0.kind == .deleted }
            self.recentDeletes[id] = Array(recent.suffix(300))
        }
        let persisted = newEntries.filter { $0.kind == .edited || persistDeleted }
        guard !persisted.isEmpty else { return }
        var entries = self.read(id)
        for entry in persisted {
            if !entries.contains(where: { $0.kind == entry.kind && $0.chatId == entry.chatId && $0.namespace == entry.namespace && $0.messageId == entry.messageId }) {
                entries.append(entry)
            }
        }
        entries = Array(entries.suffix(1000))
        self.loaded[id] = entries
        try? JSONEncoder().encode(entries).write(to: self.file(id), options: [.atomic, .completeFileProtection])
    }
}

public enum SidegramRecentActions {
    public struct Entry: Codable {
        public enum Kind: String, Codable {
            case deleted, service
        }

        public let kind: Kind
        public let peerId: Int64
        public let messageId: Int32
        public let timestamp: Int32
        public let isOutgoing: Bool?
        public let chatTitle: String
        public let author: String?
        fileprivate let authorData: Data?

        public var archivedAuthor: EnginePeer? {
            guard let authorData,
                  let peer = PostboxDecoder(buffer: MemoryBuffer(data: authorData)).decodeRootObject() as? Peer else {
                return nil
            }
            return EnginePeer(peer)
        }
        public let text: String
        public let photoPreview: Data?
        public let photoCaption: String?
    }

    private struct Key: Hashable {
        let kind: Entry.Kind
        let peerId: Int64
        let messageId: Int32

        init(_ entry: Entry) {
            self.kind = entry.kind
            self.peerId = entry.peerId
            self.messageId = entry.messageId
        }
    }

    public typealias Formatter = (EngineMessage, PeerId, Entry.Kind) -> (chatTitle: String, author: String?, text: String)?

    private static let formatter = Atomic<Formatter?>(value: nil)
    private static let activeSince = Atomic<Int32?>(value: nil)
    private static let queue = Queue(name: "SidegramRecentActions", qos: .utility)
    private static let changes = ValuePipe<PeerId>()
    private static var loaded: [PeerId: [Entry]] = [:]
    private static let retention: Int32 = 7 * 24 * 60 * 60

    public static var enabled: Bool {
        get { UserDefaults.standard.bool(forKey: "Sidegram.RecentActions.Enabled") }
        set { UserDefaults.standard.set(newValue, forKey: "Sidegram.RecentActions.Enabled") }
    }

    public static func configure(formatter: @escaping Formatter) {
        _ = self.formatter.swap(formatter)
    }

    public static func setApplicationActive(_ active: Bool) {
        _ = self.activeSince.modify { active ? ($0 ?? self.now) : nil }
    }

    static var captureStart: Int32? {
        return self.enabled ? self.activeSince.with { $0 } : nil
    }

    public static func supportsLocalLog(peer: EnginePeer) -> Bool {
        switch peer {
        case let .channel(channel):
            return channel.participationStatus == .member && channel.adminRights == nil && !channel.flags.contains(.isCreator)
        case let .legacyGroup(group):
            return group.membership == .Member && group.role == .member
        default:
            return false
        }
    }

    private static var now: Int32 {
        return Int32(Date().timeIntervalSince1970)
    }

    static func entry(for message: Message, kind: Entry.Kind, accountId: PeerId, captureStart: Int32, mediaBox: MediaBox) -> Entry? {
        guard self.captureStart == captureStart,
              message.id.namespace == Namespaces.Message.Cloud,
              message.adAttribute == nil,
              message.minAutoremoveOrClearTimeout == nil,
              !message.isCopyProtected(),
              let peer = message.peers[message.id.peerId],
              self.supportsLocalLog(peer: EnginePeer(peer)),
              kind != .service || message.timestamp >= captureStart,
              let formatted = self.formatter.with({ $0 })?(EngineMessage(message), accountId, kind),
              !formatted.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        let authorData: Data?
        if kind == .deleted, let author = message.author {
            let encoder = PostboxEncoder()
            encoder.encodeRootObject(author)
            authorData = encoder.makeData()
        } else {
            authorData = nil
        }

        return Entry(kind: kind, peerId: peer.id.toInt64(), messageId: message.id.id, timestamp: kind == .service ? message.timestamp : self.now, isOutgoing: !message.effectivelyIncoming(accountId), chatTitle: formatted.chatTitle, author: formatted.author, authorData: authorData, text: formatted.text, photoPreview: kind == .deleted ? self.cachedPhotoPreview(message, mediaBox: mediaBox) : nil, photoCaption: kind == .deleted && !message.text.isEmpty ? message.text : nil)
    }

    private static func cachedPhotoPreview(_ message: Message, mediaBox: MediaBox) -> Data? {
        for case let photo as TelegramMediaImage in message.media {
            for representation in photo.representations.reversed() {
                guard let path = mediaBox.completedResourcePath(representation.resource),
                      let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else {
                    continue
                }
                for size in [320, 160] {
                    let options: [CFString: Any] = [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceThumbnailMaxPixelSize: size
                    ]
                    guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
                        continue
                    }
                    let data = NSMutableData()
                    guard let destination = CGImageDestinationCreateWithData(data as CFMutableData, "public.jpeg" as CFString, 1, nil) else {
                        continue
                    }
                    CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.65] as CFDictionary)
                    if CGImageDestinationFinalize(destination), data.length <= 16 * 1024 {
                        return data as Data
                    }
                }
            }
        }
        return nil
    }

    private static func file(_ accountId: PeerId) throws -> URL {
        let directory = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return directory.appendingPathComponent("SidegramRecentActions-\(accountId.toInt64()).json")
    }

    private static func read(_ accountId: PeerId) -> [Entry] {
        let cutoff = self.now - self.retention
        if let entries = self.loaded[accountId] {
            return entries.filter { $0.timestamp >= cutoff }
        }
        let stored = (try? JSONDecoder().decode([Entry].self, from: Data(contentsOf: self.file(accountId)))) ?? []
        let entries = stored.filter { $0.timestamp >= cutoff }
        self.loaded[accountId] = entries
        if self.enabled && entries.count != stored.count {
            try? self.write(entries, accountId: accountId)
        }
        return entries
    }

    private static func write(_ entries: [Entry], accountId: PeerId) throws {
        try JSONEncoder().encode(entries).write(to: self.file(accountId), options: [.atomic, .completeFileProtection])
        self.loaded[accountId] = entries
    }

    static func record(_ newEntries: [Entry], accountId: PeerId, captureStart: Int32) {
        guard !newEntries.isEmpty, self.captureStart == captureStart else { return }
        self.queue.async {
            guard self.captureStart == captureStart else { return }
            var entries = self.read(accountId)
            var seen = Set(entries.map(Key.init))
            let additions = newEntries.filter { seen.insert(Key($0)).inserted }
            guard !additions.isEmpty else { return }
            entries.append(contentsOf: additions)
            entries.sort { $0.timestamp < $1.timestamp }
            guard self.captureStart == captureStart else { return }
            do {
                try self.write(Array(entries.suffix(5000)), accountId: accountId)
                self.changes.putNext(accountId)
            } catch {
                Logger.shared.log("SidegramRecentActions", "Could not write the local log")
            }
        }
    }

    public static func history(accountId: PeerId, peerId: PeerId?) -> Signal<[Entry], NoError> {
        return Signal { subscriber in
            let disposable = MetaDisposable()
            self.queue.async {
                func emit() {
                    let entries = self.read(accountId)
                    let chatId = peerId?.toInt64()
                    subscriber.putNext(entries.filter { chatId == nil || $0.peerId == chatId })
                }
                disposable.set(self.changes.signal().start(next: { changedAccountId in
                    if changedAccountId == accountId {
                        emit()
                    }
                }))
                emit()
            }
            return disposable
        }
    }

    public static func clear(accountId: PeerId, completion: @escaping (Error?) -> Void) {
        self.queue.async {
            do {
                try self.write([], accountId: accountId)
                self.changes.putNext(accountId)
                completion(nil)
            } catch {
                completion(error)
            }
        }
    }
}
