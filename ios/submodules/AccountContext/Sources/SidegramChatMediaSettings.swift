import Foundation
import UIKit
import Postbox
import TelegramCore
import SwiftSignalKit
import MusicAlbumArtResources

public enum SidegramChatMediaSettings {
    public static var hideGalleryCamera: Bool {
        get { UserDefaults.standard.bool(forKey: "Sidegram.HideGalleryCamera") }
        set { UserDefaults.standard.set(newValue, forKey: "Sidegram.HideGalleryCamera") }
    }

    public static var sendVideosAsCircles: Bool {
        get { UserDefaults.standard.bool(forKey: "Sidegram.SendVideosAsCircles") }
        set { UserDefaults.standard.set(newValue, forKey: "Sidegram.SendVideosAsCircles") }
    }

    public static var useRearCircleCamera: Bool {
        get { UserDefaults.standard.bool(forKey: "Sidegram.UseRearCircleCamera") }
        set { UserDefaults.standard.set(newValue, forKey: "Sidegram.UseRearCircleCamera") }
    }
}

public enum SidegramChatAppearanceSettings {
    public static var editMessagePriceWithKeyboard: Bool {
        get { UserDefaults.standard.bool(forKey: "Sidegram.EditMessagePriceWithKeyboard") }
        set { UserDefaults.standard.set(newValue, forKey: "Sidegram.EditMessagePriceWithKeyboard") }
    }
}

public enum SidegramGiftSendingSettings {
    public static var multipleGifts: Bool {
        get { UserDefaults.standard.bool(forKey: "Sidegram.MultipleGiftSending") }
        set { UserDefaults.standard.set(newValue, forKey: "Sidegram.MultipleGiftSending") }
    }
}

public enum SidegramGiftFeature: String {
    case manager, presets

    public static let changed = Notification.Name("SidegramGiftFeaturesChanged")

    public var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "Sidegram.GiftFeature.\(self.rawValue)") as? Bool ?? true }
        nonmutating set {
            UserDefaults.standard.set(newValue, forKey: "Sidegram.GiftFeature.\(self.rawValue)")
            NotificationCenter.default.post(name: Self.changed, object: nil)
        }
    }
}

public enum SidegramAvatarStatusSettings {
    public static var showOnline: Bool {
        get { UserDefaults.standard.object(forKey: "Sidegram.AvatarOnline") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "Sidegram.AvatarOnline") }
    }

    public static var showBlocked: Bool {
        get { UserDefaults.standard.object(forKey: "Sidegram.AvatarBlocked") as? Bool ?? UserDefaults.standard.bool(forKey: "Sidegram.AvatarTyping") }
        set { UserDefaults.standard.set(newValue, forKey: "Sidegram.AvatarBlocked") }
    }
}

public enum SidegramDisplayOption: String {
    case reactionGlow, hideEmptyChatGreeting
    case registrationMonth, messageSeconds, disableCameraSwipe, hideBusinessBot, serviceTime, revealMediaSpoilers, foldersAtBottom, editMessagesLocally, roleNameShimmer, hideProfileExtraLabels

    case avatarProfileBackground, sharpAvatarProfileBackground, darkAvatarProfileBackground, fullGiftBackground, moreChannelAdminTools, profileColorInSettings

    case fixInvisibleProfileName, profileAvatarFade, plainChatHeader, fullChannelViews, hideWalletBalanceAmount, profileMusicBubble, compactPresence

    public var enabled: Bool {
        get {
            UserDefaults.standard.object(forKey: "Sidegram.Display.\(self.rawValue)") as? Bool
                ?? (self == .darkAvatarProfileBackground || self == .registrationMonth)
        }
        nonmutating set {
            UserDefaults.standard.set(newValue, forKey: "Sidegram.Display.\(self.rawValue)")
            switch self {
            case .registrationMonth, .avatarProfileBackground, .sharpAvatarProfileBackground, .darkAvatarProfileBackground, .hideProfileExtraLabels, .profileColorInSettings, .fixInvisibleProfileName, .profileAvatarFade, .hideWalletBalanceAmount, .profileMusicBubble, .compactPresence:
                NotificationCenter.default.post(name: SidegramProfilePalette.changed, object: nil)
            default:
                break
            }
        }
    }
}

public struct SidegramProfilePalette: Codable, Equatable {
    public static let changed = Notification.Name("Sidegram.ProfilePaletteChanged")

    public let inner: UInt32
    public let outer: UInt32

    public init(inner: UInt32, outer: UInt32) {
        self.inner = inner
        self.outer = outer
    }

    public var nameGradientColors: [UIColor] {
        let start = UIColor(red: CGFloat((self.inner >> 16) & 255) / 255, green: CGFloat((self.inner >> 8) & 255) / 255, blue: CGFloat(self.inner & 255) / 255, alpha: 1)
        let end = UIColor(red: CGFloat((self.outer >> 16) & 255) / 255, green: CGFloat((self.outer >> 8) & 255) / 255, blue: CGFloat(self.outer & 255) / 255, alpha: 1)
        var h0: CGFloat = 0, s0: CGFloat = 0, b0: CGFloat = 0
        var h1: CGFloat = 0, s1: CGFloat = 0, b1: CGFloat = 0
        guard start.getHue(&h0, saturation: &s0, brightness: &b0, alpha: nil),
              end.getHue(&h1, saturation: &s1, brightness: &b1, alpha: nil) else { return [start, end] }
        if s0 < 0.01 { h0 = h1 }
        if s1 < 0.01 { h1 = h0 }
        let delta = h1 - h0
        let hueStep = delta > 0.5 ? delta - 1 : delta < -0.5 ? delta + 1 : delta
        return (0...4).map { index in
            let fraction = CGFloat(index) / 4
            let hue = (h0 + hueStep * fraction + 1).truncatingRemainder(dividingBy: 1)
            return UIColor(hue: hue, saturation: s0 + (s1 - s0) * fraction, brightness: b0 + (b1 - b0) * fraction, alpha: 1)
        }
    }

    private static func key(_ peerId: PeerId) -> String {
        return "Sidegram.ProfilePalette.\(peerId.toInt64())"
    }

    public static func load(peerId: PeerId) -> SidegramProfilePalette? {
        return UserDefaults.standard.data(forKey: self.key(peerId)).flatMap {
            try? JSONDecoder().decode(SidegramProfilePalette.self, from: $0)
        }
    }

    public static func save(_ palette: SidegramProfilePalette?, peerId: PeerId) {
        let key = self.key(peerId)
        if let palette {
            guard let data = try? JSONEncoder().encode(palette) else { return }
            UserDefaults.standard.set(data, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
        NotificationCenter.default.post(name: self.changed, object: nil)
    }
}

public enum SidegramGhostOption: String {
    case enabled, messages, stories, online, typing, protectViewOnce, revealOnSend, autoOffline
    case chatListButton, homeScreenShortcut

    private static let revision = ValuePipe<Void>()

    public static var updates: Signal<Void, NoError> {
        return .single(()) |> then(self.revision.signal())
    }

    private func key(_ accountId: PeerId) -> String {
        return "Sidegram.Ghost.\(accountId.toInt64()).\(self.rawValue)"
    }

    public func value(_ accountId: PeerId) -> Bool {
        return UserDefaults.standard.object(forKey: self.key(accountId)) as? Bool
            ?? ([Self.messages, .stories, .online, .typing, .autoOffline].contains(self))
    }

    public func set(_ value: Bool, accountId: PeerId) {
        UserDefaults.standard.set(value, forKey: self.key(accountId))
        Self.revision.putNext(())
    }

    private static func exceptionKey(_ accountId: PeerId) -> String {
        return "Sidegram.Ghost.\(accountId.toInt64()).Exceptions"
    }

    public static func exceptions(_ accountId: PeerId) -> [String: [String: String]] {
        return UserDefaults.standard.dictionary(forKey: self.exceptionKey(accountId)) as? [String: [String: String]] ?? [:]
    }

    public static func setException(_ enabled: Bool?, title: String, peerId: String, accountId: PeerId) {
        var entries = self.exceptions(accountId)
        entries[peerId] = enabled.map { ["state": $0 ? "on" : "off", "title": title] }
        UserDefaults.standard.set(entries, forKey: self.exceptionKey(accountId))
        self.revision.putNext(())
    }

    private static let revealing = Atomic<[PeerId: Date]>(value: [:])

    public func hides(_ accountId: PeerId, peerId: PeerId? = nil) -> Bool {
        if peerId?.namespace == Namespaces.Peer.SecretChat { return false }
        let override = peerId.flatMap { Self.exceptions(accountId)[String($0.toInt64())]?["state"] }
        guard self.value(accountId), override.map({ $0 == "on" }) ?? Self.enabled.value(accountId) else { return false }
        return !Self.revealing.with { ($0[accountId] ?? .distantPast) > Date() }
    }

    public static func revealAfterSending(accountId: PeerId, peerId: PeerId) {
        guard Self.revealOnSend.value(accountId), peerId.namespace != Namespaces.Peer.SecretChat,
              Self.enabled.value(accountId) else { return }
        if !Self.autoOffline.value(accountId) {
            Self.enabled.set(false, accountId: accountId)
            return
        }

        let until = Date().addingTimeInterval(10)
        _ = Self.revealing.modify { values in
            var values = values
            values[accountId] = until
            return values
        }
        Self.revision.putNext(())
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
            _ = Self.revealing.modify { values in
                var values = values
                if values[accountId] == until { values.removeValue(forKey: accountId) }
                return values
            }
            Self.revision.putNext(())
        }
    }
}

public enum SidegramVisibilityOption: String {
    case settingsPhone, advertisingPosts, sponsoredMessages, recordingButton, pinnedBanner, composerGift
    case birthdays, recommendations, joinedChannelRecommendations, profileSimilarChannels, profileSimilarBots
    case proxySponsor, profilePhones

    public var enabled: Bool {
        get {
            UserDefaults.standard.object(forKey: "Sidegram.Visibility." + self.rawValue) as? Bool
                ?? (self == .joinedChannelRecommendations || self == .profileSimilarChannels || self == .profileSimilarBots)
        }
        nonmutating set {
            UserDefaults.standard.set(newValue, forKey: "Sidegram.Visibility." + self.rawValue)
        }
    }

    public static func hidesProfilePhone(previouslyHidden: Bool) -> Bool {
        return UserDefaults.standard.object(forKey: "Sidegram.Visibility.profilePhones") as? Bool ?? previouslyHidden
    }

    public static var advertisingKeywords: [String] {
        get {
            UserDefaults.standard.stringArray(forKey: "Sidegram.Visibility.AdvertisingKeywords")
                ?? ["#реклама", "#ad", "erid:", "на правах рекламы"]
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "Sidegram.Visibility.AdvertisingKeywords")
        }
    }

    public var hidesRecommendation: Bool {
        return Self.recommendations.enabled && self.enabled
    }
}

public enum SidegramRoleColor: String {
    case admin, owner

    public var rgb: UInt32 {
        get {
            let key = "Sidegram.Display.RoleColor." + self.rawValue
            return (UserDefaults.standard.object(forKey: key) as? NSNumber)?.uint32Value
                ?? (self == .owner ? 0x956ac8 : 0x49a355)
        }
        nonmutating set {
            UserDefaults.standard.set(Int(newValue), forKey: "Sidegram.Display.RoleColor." + self.rawValue)
        }
    }
}

public enum SidegramLocalMessageText {
    private static func key(_ id: MessageId, accountPeerId: Int64) -> String {
        return "Sidegram.LocalMessageText.\(accountPeerId).\(id.peerId.toInt64()).\(id.namespace).\(id.id)"
    }

    public static func get(_ id: MessageId, accountPeerId: Int64) -> String? {
        return UserDefaults.standard.string(forKey: self.key(id, accountPeerId: accountPeerId))
    }

    public static func set(_ text: String?, id: MessageId, accountPeerId: Int64) {
        UserDefaults.standard.set(text, forKey: self.key(id, accountPeerId: accountPeerId))
    }

    public static func media(_ id: MessageId, accountPeerId: Int64) -> AnyMediaReference? {
        let key = self.key(id, accountPeerId: accountPeerId) + ".media"
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        guard let media = PostboxDecoder(buffer: MemoryBuffer(data: data)).decodeRootObject() as? Media else { return nil }
        return .standalone(media: media)
    }

    public static func setMedia(_ media: AnyMediaReference?, id: MessageId, accountPeerId: Int64) {
        let key = self.key(id, accountPeerId: accountPeerId) + ".media"
        let previous = self.media(id, accountPeerId: accountPeerId)?.media
        if let media {
            let encoder = PostboxEncoder()
            encoder.encodeRootObject(media.media)
            UserDefaults.standard.set(encoder.makeData(), forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
        let previousResource = (previous as? TelegramMediaFile)?.resource
            ?? (previous as? TelegramMediaImage)?.representations.first?.resource
        let currentResource = (media?.media as? TelegramMediaFile)?.resource
            ?? (media?.media as? TelegramMediaImage)?.representations.first?.resource
        if let resource = previousResource as? LocalFileReferenceMediaResource, resource.id != currentResource?.id {
            let url = URL(fileURLWithPath: resource.localFilePath)
            let directory = self.photoURL(id, accountPeerId: accountPeerId).deletingLastPathComponent()
            if url.deletingLastPathComponent() == directory {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }

    public static func entities(_ id: MessageId, accountPeerId: Int64) -> [MessageTextEntity] {
        let key = self.key(id, accountPeerId: accountPeerId) + ".entities"
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (PostboxDecoder(buffer: MemoryBuffer(data: data)).decodeRootObject() as? TextEntitiesMessageAttribute)?.entities ?? []
    }

    public static func setEntities(_ entities: [MessageTextEntity], id: MessageId, accountPeerId: Int64) {
        let key = self.key(id, accountPeerId: accountPeerId) + ".entities"
        guard !entities.isEmpty else {
            UserDefaults.standard.removeObject(forKey: key)
            return
        }
        let encoder = PostboxEncoder()
        encoder.encodeRootObject(TextEntitiesMessageAttribute(entities: entities))
        UserDefaults.standard.set(encoder.makeData(), forKey: key)
    }

    public static func displayMessage(_ message: EngineRawMessage, accountPeerId: Int64) -> EngineRawMessage {
        let text = self.get(message.id, accountPeerId: accountPeerId)
        let media = self.media(message.id, accountPeerId: accountPeerId)
        guard text != nil || media != nil else { return message }
        var result = message
        if let text {
            result = result.withUpdatedText(text)
        }
        if let media {
            result = result.withUpdatedMedia([media.media])
        }
        var attributes = result.attributes.filter { attribute in
            return !(attribute is EditedMessageAttribute) && (text == nil || (!(attribute is TextEntitiesMessageAttribute) && !(attribute is RichTextMessageAttribute)))
        }
        if text != nil {
            let entities = self.entities(message.id, accountPeerId: accountPeerId)
            if !entities.isEmpty {
                attributes.append(TextEntitiesMessageAttribute(entities: entities))
            }
        }
        return result.withUpdatedAttributes(attributes)
    }

    public static func photoURL(_ id: MessageId, accountPeerId: Int64) -> URL {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SidegramLocalPhotos", isDirectory: true)
        return directory.appendingPathComponent(self.key(id, accountPeerId: accountPeerId) + ".jpg")
    }

    public static func setPhoto(_ data: Data?, id: MessageId, accountPeerId: Int64) throws {
        let url = self.photoURL(id, accountPeerId: accountPeerId)
        if let data {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        } else if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }

}

public enum SidegramMusicOption: String {
    case immersive, largeCover, coverTint, equalizer, smoothTransition, lyrics, miniPlayerLyrics

    private static let liveMiniPlayerLyrics = ValuePromise(SidegramMusicOption.miniPlayerLyrics.enabled, ignoreRepeated: true)

    public static var miniPlayerLyricsUpdates: Signal<Bool, NoError> {
        self.liveMiniPlayerLyrics.get()
    }

    public var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "Sidegram.Music.\(self.rawValue)") as? Bool ?? (self == .largeCover || self == .coverTint) }
        nonmutating set {
            UserDefaults.standard.set(newValue, forKey: "Sidegram.Music.\(self.rawValue)")
            if self == .equalizer {
                SidegramEqualizerPreset.settingsChanged()
            } else if self == .miniPlayerLyrics {
                Self.liveMiniPlayerLyrics.set(newValue)
            }
        }
    }
}

public enum SidegramEqualizerPreset: String, CaseIterable {
    case balanced, bass, treble

    private struct Gains: Equatable {
        let bass: Float
        let treble: Float
    }

    private static let liveGains = ValuePromise(currentGains, ignoreRepeated: true)

    private static var currentGains: Gains {
        let (bass, treble) = SidegramMusicOption.equalizer.enabled ? self.selected.gains : (0, 0)
        return Gains(bass: bass, treble: treble)
    }

    public static var updates: Signal<(bass: Float, treble: Float), NoError> {
        return self.liveGains.get() |> map { (bass: $0.bass, treble: $0.treble) }
    }

    fileprivate static func settingsChanged() {
        self.liveGains.set(self.currentGains)
    }

    public static var selected: Self {
        get {
            UserDefaults.standard.string(forKey: "Sidegram.Music.EqualizerPreset").flatMap(Self.init(rawValue:)) ?? .balanced
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "Sidegram.Music.EqualizerPreset")
            self.settingsChanged()
        }
    }

    public var gains: (bass: Float, treble: Float) {
        switch self {
        case .balanced: return (3, 2)
        case .bass: return (6, 0)
        case .treble: return (0, 5)
        }
    }
}

public enum SidegramLocalMusic {
    private static let changes = ValuePipe<EnginePeer.Id>()
    private static let messageMarker: Int64 = 0x534944454752414D

    private static func key(_ peerId: EnginePeer.Id) -> String {
        return "Sidegram.LocalMusic.\(peerId.toInt64())"
    }

    public static func tracks(peerId: EnginePeer.Id) -> [FileMediaReference] {
        let data = UserDefaults.standard.array(forKey: self.key(peerId)) as? [Data] ?? []
        return data.compactMap { FileMediaReference(decoder: PostboxDecoder(buffer: MemoryBuffer(data: $0))) }
    }

    public static func updates(peerId: EnginePeer.Id) -> Signal<[FileMediaReference], NoError> {
        return Signal { subscriber in
            let disposable = self.changes.signal().start(next: { changedPeerId in
                if changedPeerId == peerId {
                    subscriber.putNext(self.tracks(peerId: peerId))
                }
            })
            subscriber.putNext(self.tracks(peerId: peerId))
            return disposable
        }
    }

    public static func toggle(peerId: EnginePeer.Id, file: FileMediaReference) {
        let current = self.tracks(peerId: peerId)
        var updated = current.filter { $0.media.fileId != file.media.fileId }
        if updated.count == current.count {
            updated.insert(file, at: 0)
        }
        let data = updated.map(self.encode)
        UserDefaults.standard.set(data, forKey: self.key(peerId))
        self.changes.putNext(peerId)
    }

    private static func encode(_ reference: FileMediaReference) -> Data {
        let encoder = PostboxEncoder()
        reference.encode(encoder)
        return encoder.makeData()
    }

    public static func originalReference(for message: EngineRawMessage) -> FileMediaReference? {
        guard self.isLibraryMessage(message), let data = message.customTags.first else { return nil }
        return FileMediaReference(decoder: PostboxDecoder(buffer: data))
    }

    public static func isLibraryMessage(_ message: EngineRawMessage) -> Bool {
        return message.id.namespace == Namespaces.Message.Local && message.globallyUniqueId == self.messageMarker
    }

    public static func albumArt(file: FileMediaReference?, title: String, artist: String) -> SharedMediaPlaybackAlbumArt {
        return SharedMediaPlaybackAlbumArt(
            thumbnailResource: ExternalMusicAlbumArtResource(file: file, title: title, performer: artist, isThumbnail: true),
            fullSizeResource: ExternalMusicAlbumArtResource(file: file, title: title, performer: artist, isThumbnail: false)
        )
    }

    public static func playlist(peerId: EnginePeer.Id, selected: EngineMedia.Id) -> PeerMessagesPlaylistLocation? {
        let tracks = self.tracks(peerId: peerId)
        guard let index = tracks.firstIndex(where: { $0.media.fileId == selected }) else { return nil }

        // Synthetic messages supply queue rows. Playback resolves each row to the original file reference.
        let messages = tracks.enumerated().map { index, reference -> EngineRawMessage in
            let id = Int32(tracks.count - index)
            return EngineRawMessage(stableId: UInt32(id), stableVersion: 0, id: EngineMessage.Id(peerId: peerId, namespace: Namespaces.Message.Local, id: id), globallyUniqueId: self.messageMarker, groupingKey: nil, groupInfo: nil, threadId: nil, timestamp: id, flags: [], tags: [.music], globalTags: [], localTags: [], customTags: [MemoryBuffer(data: self.encode(reference))], forwardInfo: nil, author: nil, text: "", attributes: [], media: [reference.media], peers: EngineSimpleDictionary(), associatedMessages: EngineSimpleDictionary(), associatedMessageIds: [], associatedMedia: [:], associatedThreadInfo: nil, associatedStories: [:])
        }
        return .custom(messages: .single((messages, Int32(messages.count), false)), canReorder: false, at: messages[index].id, loadMore: nil, hidePanel: false)
    }
}
