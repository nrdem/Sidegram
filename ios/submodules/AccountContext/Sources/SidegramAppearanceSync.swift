import Foundation
import UIKit
import Security
import Postbox
import TelegramCore
import SwiftSignalKit
import Display
import TelegramPresentationData

public struct SidegramSharedAppearance: Codable, Equatable {
    public let avatar: String?
    public let memberBackground: String?
    public let replyBackground: String?
    public let palette: SidegramProfilePalette?
    public let badgeEmojiFileId: Int64?
    public let badgeStarsEnabled: Bool?
    public let nameColors: SidegramProfilePalette?
}

public final class SidegramAppearanceSync {
    public static let shared = SidegramAppearanceSync()

    public static let changed = Notification.Name("SidegramSharedAppearanceChanged")

    private struct ProfileBadge: Decodable {
        let badgeEmojiFileId: Int64?
        let badgeStarsEnabled: Bool?
    }

    public static func localProfileURL(peerId: Int64) throws -> URL {
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return root.appendingPathComponent("SidegramProfiles", isDirectory: true).appendingPathComponent("\(peerId).plist")
    }

    private static func localBadge(peerId: Int64) -> ProfileBadge? {
        guard let url = try? localProfileURL(peerId: peerId), let data = try? Data(contentsOf: url) else { return nil }
        return try? PropertyListDecoder().decode(ProfileBadge.self, from: data)
    }

    public func badgeEmojiFileId(for peerId: PeerId, accountId: PeerId) -> Int64? {
        if peerId == accountId {
            return Self.localBadge(peerId: peerId.toInt64())?.badgeEmojiFileId
        }
        return self.appearance(for: peerId, fetchIfNeeded: true)?.badgeEmojiFileId
    }

    public static let nameColorsChanged = Notification.Name("SidegramNameColorsChanged")

    public static func localNameColors(peerId: PeerId) -> SidegramProfilePalette? {
        let key = "Sidegram.NameColors.\(peerId.toInt64())"
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(SidegramProfilePalette.self, from: data)
    }

    public static func saveNameColors(_ colors: SidegramProfilePalette?, context: AccountContext) {
        let peerId = context.account.peerId
        let key = "Sidegram.NameColors.\(peerId.toInt64())"
        UserDefaults.standard.set(colors.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
        NotificationCenter.default.post(name: nameColorsChanged, object: peerId)
        NotificationCenter.default.post(name: changed, object: peerId)
        shared.publish(context: context)
    }

    public func nameColors(for peerId: PeerId, accountId: PeerId, fetchIfNeeded: Bool = true) -> SidegramProfilePalette? {
        if peerId == accountId {
            return Self.localNameColors(peerId: peerId)
        }
        return appearance(for: peerId, fetchIfNeeded: fetchIfNeeded)?.nameColors
    }

    private struct Login: Decodable {
        let receipt: String
        let bot: String
        let payload: String
    }

    private struct Access: Decodable {
        let token: String
    }

    private struct RequestError: Swift.Error {
        let status: Int
    }

    private struct CacheEntry {
        var appearance: SidegramSharedAppearance?
        var expires: Date
    }

    private let endpoint = URL(string: "https://api.67671488.xyz")!
    private let lock = NSLock()
    private var cache: [PeerId: CacheEntry] = [:]
    private var pendingReads = Set<PeerId>()
    private var queuedReads: [PeerId] = []
    private var activeReads = 0
    private let session: URLSession
    private var confirmingAccounts = Set<PeerId>()
    private var publicationTimers: [PeerId: DispatchWorkItem] = [:]
    private var activeUploads = Set<PeerId>()
    private var desiredUploads = Set<PeerId>()
    private var retries: [PeerId: Int] = [:]
    private var subscriptionPromptAccounts = Set<PeerId>()
    private var pendingAppearanceSelections: [PeerId: () -> Void] = [:]

    private init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 15
        session = URLSession(configuration: config)
    }

    public func appearance(for peerId: PeerId, fetchIfNeeded: Bool = false, prioritize: Bool = false, refresh: Bool = false) -> SidegramSharedAppearance? {
        guard peerId.namespace == Namespaces.Peer.CloudUser, peerId.id._internalGetInt64Value() > 0,
              !Bundle.main.bundlePath.hasSuffix(".appex") else { return nil }

        lock.lock()
        let current = cache[peerId]
        var startRead = false
        if fetchIfNeeded && (refresh || (current?.expires ?? .distantPast) <= Date()) {
            if prioritize, let index = queuedReads.firstIndex(of: peerId) {
                queuedReads.remove(at: index)
                queuedReads.insert(peerId, at: 0)
            } else if (pendingReads.count < 128 || prioritize), pendingReads.insert(peerId).inserted {
                if activeReads < 4 || (prioritize && activeReads == 4) {
                    activeReads += 1
                    startRead = true
                } else if prioritize {
                    queuedReads.insert(peerId, at: 0)
                } else {
                    queuedReads.append(peerId)
                }
            }
        }
        lock.unlock()
        if startRead {
            fetchAppearance(peerId)
        }
        return current?.appearance
    }

    private func fetchAppearance(_ peerId: PeerId) {
        request("GET", "v1/profiles/\(peerId.id._internalGetInt64Value())") { result in
            let decoded = (try? result.get()).flatMap { try? JSONDecoder().decode(SidegramSharedAppearance.self, from: $0) }
            self.lock.lock()
            self.pendingReads.remove(peerId)
            let previous = self.cache[peerId]?.appearance
            if self.cache.count >= 4096 && self.cache[peerId] == nil,
               let oldest = self.cache.min(by: { $0.value.expires < $1.value.expires })?.key {
                self.cache.removeValue(forKey: oldest)
            }
            self.cache[peerId] = CacheEntry(appearance: decoded ?? previous, expires: Date().addingTimeInterval(decoded == nil ? 15 : 3.5))
            let nextPeer = self.queuedReads.isEmpty ? nil : self.queuedReads.removeFirst()
            if nextPeer == nil {
                self.activeReads -= 1
            }
            self.lock.unlock()
            if let nextPeer {
                self.fetchAppearance(nextPeer)
            }
            if let decoded, decoded != previous, previous != nil || decoded != SidegramSharedAppearance(avatar: nil, memberBackground: nil, replyBackground: nil, palette: nil, badgeEmojiFileId: nil, badgeStarsEnabled: nil, nameColors: nil) {
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: Self.changed, object: peerId)
                }
            }
        }
    }

    public func cachedMemberBackground(for peerId: PeerId) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return cache[peerId]?.appearance?.memberBackground
    }

    public func canPublish(_ peerId: PeerId) -> Bool {
        return self.token(peerId) != nil
    }

    public func publish(context: AccountContext) {
        DispatchQueue.main.async {
            let peerId = context.account.peerId
            self.publicationTimers[peerId]?.cancel()
            let timer = DispatchWorkItem {
                self.publicationTimers.removeValue(forKey: peerId)
                guard self.canPublish(peerId) else {
                    if !self.confirmingAccounts.contains(peerId) {
                        self.confirmAccount(context: context, completion: { _ in })
                    }
                    return
                }
                self.retries[peerId] = 0
                self.desiredUploads.insert(peerId)
                self.sendNext(context)
            }
            self.publicationTimers[peerId] = timer
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: timer)
        }
    }

    public func confirmAccount(context: AccountContext, completion: @escaping (Bool) -> Void) {
        let peerId = context.account.peerId
        guard self.confirmingAccounts.insert(peerId).inserted else {
            completion(false)
            return
        }
        let finish: (Bool) -> Void = { success in
            self.confirmingAccounts.remove(peerId)
            completion(success)
        }
        let peer = String(peerId.id._internalGetInt64Value())
        guard let body = try? JSONSerialization.data(withJSONObject: ["peer": peer, "automatic": true]) else {
            finish(false)
            return
        }
        self.request("POST", "v1/link", body: body) { result in
            let login = (try? result.get()).flatMap { try? JSONDecoder().decode(Login.self, from: $0) }
            DispatchQueue.main.async {
                guard let login else {
                    finish(false)
                    return
                }
                let bot = context.engine.peers.resolvePeerByName(name: login.bot, referrer: nil)
                |> filter { result in
                    if case .result = result { return true }
                    return false
                }
                |> take(1)
                |> timeout(12, queue: .mainQueue(), alternate: .single(.result(nil)))
                |> deliverOnMainQueue
                let _ = bot.startStandalone(next: { result in
                    guard case let .result(.user(user)?) = result, user.botInfo != nil else {
                        finish(false)
                        return
                    }
                    self.startConfirmationBot(user.id, login: login, context: context, completion: finish)
                })
            }
        }
    }

    private func startConfirmationBot(_ botId: PeerId, login: Login, context: AccountContext, completion: @escaping (Bool) -> Void) {
        let index = TelegramEngine.EngineData.Item.Messages.ChatListIndex(id: botId)
        let topMessage = TelegramEngine.EngineData.Item.Messages.TopMessage(id: botId)
        let _ = (context.engine.data.get(index, topMessage)
        |> deliverOnMainQueue).startStandalone(next: { chatIndex, previousMessage in
            let createdForConfirmation = chatIndex == nil && previousMessage == nil
            let _ = (context.engine.messages.requestStartBot(botPeerId: botId, payload: login.payload)
            |> timeout(15, queue: .mainQueue(), alternate: .complete())
            |> deliverOnMainQueue).startStandalone(completed: {
                self.completeLogin(login, context: context, deadline: Date().addingTimeInterval(35)) { success in
                    if success && createdForConfirmation {
                        // Only remove a new dialog whose latest message is still this exact verification command.
                        let _ = (context.engine.data.get(topMessage)
                        |> deliverOnMainQueue).startStandalone(next: { message in
                            guard let message, message.author?.id == context.account.peerId,
                                  message.text == "/start " + login.payload else { return }
                            let _ = context.engine.peers.removePeerChat(peerId: botId, reportChatSpam: false).startStandalone()
                        })
                    }
                    completion(success)
                }
            })
        })
    }

    private func completeLogin(_ login: Login, context: AccountContext, deadline: Date, completion: @escaping (Bool) -> Void) {
        guard Date() < deadline, let body = try? JSONEncoder().encode(["receipt": login.receipt]) else {
            completion(false)
            return
        }
        self.request("POST", "v1/link/complete", body: body) { result in
            DispatchQueue.main.async {
                guard let data = try? result.get() else {
                    completion(false)
                    return
                }
                if let access = try? JSONDecoder().decode(Access.self, from: data) {
                    let saved = self.saveToken(access.token, peerId: context.account.peerId)
                    if saved {
                        self.publish(context: context)
                    completion(true)
                    } else {
                        completion(false)
                    }
                    return
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    self.completeLogin(login, context: context, deadline: deadline, completion: completion)
                }
            }
        }
    }

    public func withAppearanceSubscription(context: AccountContext, apply: @escaping () -> Void) {
        let peerId = context.account.peerId
        guard self.pendingAppearanceSelections.updateValue(apply, forKey: peerId) == nil else { return }
        let signal = context.engine.peers.resolvePeerByName(name: "sidegram", referrer: nil, ageLimit: -1)
        |> filter { result in
            if case .result = result { return true }
            return false
        }
        |> take(1)
        |> timeout(12, queue: .mainQueue(), alternate: .single(.result(nil)))
        |> deliverOnMainQueue
        let _ = signal.startStandalone(next: { result in
            guard let apply = self.pendingAppearanceSelections.removeValue(forKey: peerId) else { return }
            if case let .result(.channel(channel)?) = result {
                if channel.participationStatus == .member {
                    apply()
                } else {
                    self.showSubscriptionPrompt(context: context, retry: {
                        self.withAppearanceSubscription(context: context, apply: apply)
                    })
                }
            } else {
                let shared = context.sharedContext
                let theme = AlertControllerTheme(presentationData: shared.currentPresentationData.with { $0 })
                let alert = standardTextAlertController(theme: theme, title: "Не удалось проверить подписку",
                    text: "Попробуй ещё раз.", actions: [TextAlertAction(type: .defaultAction, title: "OK", action: {})])
                shared.presentGlobalController(alert, nil)
            }
        })
    }

    private func showSubscriptionPrompt(context: AccountContext, retry: (() -> Void)? = nil) {
        let peerId = context.account.peerId
        let shared = context.sharedContext
        guard shared.applicationBindings.isMainApp, self.subscriptionPromptAccounts.insert(peerId).inserted else { return }
        let theme = AlertControllerTheme(presentationData: shared.currentPresentationData.with { $0 })
        let alert = standardTextAlertController(theme: theme, title: "Подпишись на @sidegram",
            text: "Подписка нужна, чтобы применять оформление Sidegram.", actions: [
                TextAlertAction(type: .defaultAction, title: "Открыть канал", action: {
                    let channel = context.engine.peers.resolvePeerByName(name: "sidegram", referrer: nil)
                    |> filter { result in
                        if case .result = result { return true }
                        return false
                    }
                    |> take(1)
                    |> timeout(12, queue: .mainQueue(), alternate: .single(.result(nil)))
                    |> deliverOnMainQueue
                    let _ = channel.startStandalone(next: { result in
                        if case let .result(.channel(peer)?) = result {
                            shared.navigateToChat(accountId: context.account.id, peerId: peer.id, messageId: nil)
                        } else {
                            shared.presentGlobalController(standardTextAlertController(theme: theme, title: "Канал недоступен",
                                text: "Попробуй открыть его ещё раз.", actions: [TextAlertAction(type: .defaultAction, title: "OK", action: {})]), nil)
                        }
                    })
                }),
                TextAlertAction(type: .genericAction, title: "Проверить подписку", action: {
                    if let retry { retry() } else { self.publish(context: context) }
                }),
                TextAlertAction(type: .genericAction, title: "Позже", action: {})
            ], actionLayout: .vertical)
        alert.dismissed = { [weak self] _ in
            self?.subscriptionPromptAccounts.remove(peerId)
        }
        shared.presentGlobalController(alert, nil)
    }

    private func sendNext(_ context: AccountContext) {
        let peerId = context.account.peerId
        guard !activeUploads.contains(peerId),
              desiredUploads.contains(peerId) else { return }
        guard let token = self.token(peerId) else {
            self.desiredUploads.remove(peerId)
            self.retries.removeValue(forKey: peerId)
            return
        }
        desiredUploads.remove(peerId)

        let defaults = UserDefaults.standard
        let key = peerId.toInt64()
        let member = defaults.string(forKey: "Sidegram.MemberNameplate.\(key)")
        let reply = defaults.integer(forKey: "Sidegram.ReplyBackground.\(key)") == SidegramReplyBackground.nameplate.rawValue
            ? (defaults.string(forKey: "Sidegram.ReplyNameplate.\(key)") ?? member) : nil
        let badge = Self.localBadge(peerId: key)
        let value = SidegramSharedAppearance(avatar: defaults.string(forKey: "Sidegram.AvatarDecoration.\(key)"),
                                             memberBackground: member, replyBackground: reply,
                                             palette: SidegramProfilePalette.load(peerId: peerId),
                                             badgeEmojiFileId: badge?.badgeEmojiFileId,
                                             badgeStarsEnabled: badge?.badgeEmojiFileId == nil ? nil : (badge?.badgeStarsEnabled ?? true),
                                             nameColors: Self.localNameColors(peerId: peerId))
        guard let data = try? JSONEncoder().encode(value) else { return }
        activeUploads.insert(peerId)
        request("PUT", "v1/me", body: data, token: token) { result in
            DispatchQueue.main.async {
                self.activeUploads.remove(peerId)
                guard self.token(peerId) == token else {
                    self.sendNext(context)
                    return
                }
                switch result {
                case .success:
                    self.retries.removeValue(forKey: peerId)
                    self.sendNext(context)
                case let .failure(error) where (error as? RequestError)?.status == 401:
                    self.removeToken(peerId)
                    self.desiredUploads.insert(peerId)
                    self.sendNext(context)
                case let .failure(error) where (error as? RequestError)?.status == 403:
                    self.retries.removeValue(forKey: peerId)
                    self.desiredUploads.remove(peerId)
                    self.showSubscriptionPrompt(context: context)
                case .failure:
                    let attempt = self.retries[peerId, default: 0]
                    if attempt < 2 {
                        self.retries[peerId] = attempt + 1
                        self.desiredUploads.insert(peerId)
                        DispatchQueue.main.asyncAfter(deadline: .now() + (attempt == 0 ? 5 : 20)) {
                            self.sendNext(context)
                        }
                    } else {
                        self.retries.removeValue(forKey: peerId)
                    }
                }
            }
        }
    }

    private func request(_ method: String, _ path: String, body: Data? = nil, token: String? = nil, completion: @escaping (Result<Data, Swift.Error>) -> Void) {
        var request = URLRequest(url: endpoint.appendingPathComponent(path))
        if path.hasPrefix("v1/listening/") {
            request.cachePolicy = .reloadIgnoringLocalCacheData
        }
        request.httpMethod = method
        request.httpBody = body
        if body != nil {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        session.dataTask(with: request) { data, response, error in
            if let error {
                completion(.failure(error))
            } else if let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode), let data {
                completion(.success(data))
            } else {
                completion(.failure(RequestError(status: (response as? HTTPURLResponse)?.statusCode ?? 0)))
            }
        }.resume()
    }

    private func query(_ peerId: PeerId) -> [String: Any] {
        return [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "Sidegram.AppearanceSync",
            kSecAttrAccount as String: String(peerId.toInt64())
        ]
    }

    private func token(_ peerId: PeerId) -> String? {
        var query = self.query(peerId)
        query[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func saveToken(_ token: String, peerId: PeerId) -> Bool {
        var query = self.query(peerId)
        let data = Data(token.utf8)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status != errSecItemNotFound {
            return status == errSecSuccess
        }
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    private func removeToken(_ peerId: PeerId) {
        SecItemDelete(self.query(peerId) as CFDictionary)
    }
}

extension SidegramAppearanceSync {
    private struct ListeningResponse: Decodable {
        let track: SidegramListeningPresence.Track?
        let validFor: Double?
    }

    private struct ListeningUpdate: Encodable {
        let publisher: UUID
        let track: SidegramListeningPresence.Track?
        let cover: Data?
    }

    func writeListening(peerId: PeerId, publisher: UUID, track: SidegramListeningPresence.Track?, completion: @escaping (Bool) -> Void) {
        guard let token = self.token(peerId) else {
            completion(track != nil)
            return
        }
        let encoder = JSONEncoder()
        var metadata = track
        metadata?.cover = nil
        let withCover = try? encoder.encode(ListeningUpdate(publisher: publisher, track: metadata, cover: track?.cover))
        guard let body = withCover.flatMap({ $0.count <= 2048 ? $0 : nil })
            ?? (try? encoder.encode(ListeningUpdate(publisher: publisher, track: metadata, cover: nil))) else {
            completion(false)
            return
        }
        self.request(track == nil ? "DELETE" : "PUT", "v1/listening", body: body, token: token) { result in
            DispatchQueue.main.async {
                let rejected: Bool
                if case let .failure(error as RequestError) = result, error.status == 401, self.token(peerId) == token {
                    self.removeToken(peerId)
                    rejected = track != nil
                } else {
                    rejected = false
                }
                completion(rejected)
            }
        }
    }

    public func readListening(peerId: PeerId, completion: @escaping (Result<SidegramListeningPresence.Snapshot?, Swift.Error>) -> Void) {
        let id = peerId.id._internalGetInt64Value()
        self.request("GET", "v1/listening/\(id)") { result in
            let snapshot = result.flatMap { data -> Result<SidegramListeningPresence.Snapshot?, Swift.Error> in
                Result {
                    let response = try JSONDecoder().decode(ListeningResponse.self, from: data)
                    guard let track = response.track, let validFor = response.validFor,
                          validFor > 0, validFor <= 24, track.duration > 0, track.duration <= 86400,
                          track.position >= 0, track.position < track.duration,
                          track.rate >= 0.25, track.rate <= 4 else { return nil }
                    return .init(track: track, validFor: validFor)
                }
            }
            DispatchQueue.main.async { completion(snapshot) }
        }
    }
}
