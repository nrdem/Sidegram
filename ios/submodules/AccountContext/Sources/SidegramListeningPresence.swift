import Foundation
import QuartzCore
import Postbox
import TelegramCore
import SwiftSignalKit
import UniversalMediaPlayer

public enum SidegramListeningPresence {
    static let didChange = Notification.Name("Sidegram.ListeningPresenceChanged")

    public struct Track: Codable {
        public let title: String
        public let artist: String
        public let position: Double
        public let duration: Double
        public let rate: Double
        public let channel: String?
        public let messageId: Int32?
        public var cover: Data? = nil
    }

    public struct Snapshot {
        public let track: Track
        let validFor: Double
        let receivedAt = CACurrentMediaTime()
        public let localArtworkFile: FileMediaReference?

        init(track: Track, validFor: Double, localArtworkFile: FileMediaReference? = nil) {
            self.track = track
            self.validFor = validFor
            self.localArtworkFile = localArtworkFile
        }

        public var position: Double {
            min(self.track.duration, self.track.position + (CACurrentMediaTime() - self.receivedAt) * self.track.rate)
        }

        public var isActive: Bool {
            CACurrentMediaTime() - self.receivedAt < self.validFor && self.position < self.track.duration
        }
    }

    // Accessed on the main queue by the media publisher and profile screens.
    private static var localSnapshots: [PeerId: Snapshot] = [:]

    public static func localSnapshot(for peerId: PeerId) -> Snapshot? {
        guard self.isEnabled(for: peerId), let snapshot = self.localSnapshots[peerId], snapshot.isActive else {
            self.localSnapshots.removeValue(forKey: peerId)
            return nil
        }
        return snapshot
    }

    fileprivate static func updateLocalSnapshot(peerId: PeerId, track: (Track, FileMediaReference)?) {
        self.localSnapshots[peerId] = track.map { Snapshot(track: $0.0, validFor: 24, localArtworkFile: $0.1) }
    }

    private static func key(_ peerId: PeerId) -> String {
        "Sidegram.ShareListening.\(peerId.toInt64())"
    }

    public static func isEnabled(for peerId: PeerId) -> Bool {
        UserDefaults.standard.bool(forKey: self.key(peerId))
    }

    public static func setEnabled(_ enabled: Bool, for peerId: PeerId) {
        UserDefaults.standard.set(enabled, forKey: self.key(peerId))
        NotificationCenter.default.post(name: self.didChange, object: nil)
    }
}

public final class SidegramListeningPublisher {
    private weak var context: AccountContext?
    private let playback = MetaDisposable()
    private let artwork = MetaDisposable()
    private let loadArtwork: (FileMediaReference, String, String) -> Signal<Data?, NoError>
    private var artworkFileId: EngineMedia.Id?
    private var cover: Data?
    private let channelLookup = MetaDisposable()
    private let visibility = MetaDisposable()
    private var observer: NSObjectProtocol?
    private var timer: Foundation.Timer?
    private var state: SharedMediaPlayerItemPlaybackState?
    private var resolvedPeer: PeerId?
    private var channelName: String?
    private let publisherId = UUID()
    private var hasPublished = false
    private var requestInFlight = false
    private var pendingUpdate = false
    private var lastConfirmationAttempt: Double?

    public init(context: AccountContext, loadArtwork: @escaping (FileMediaReference, String, String) -> Signal<Data?, NoError>) {
        self.loadArtwork = loadArtwork
        self.context = context
        self.observer = NotificationCenter.default.addObserver(forName: SidegramListeningPresence.didChange, object: nil, queue: .main) { [weak self] _ in
            self?.update()
        }
        // Subscribe after account initialization.
        DispatchQueue.main.async { [weak self] in
            guard let self, let context = self.context else { return }
            self.playback.set((context.sharedContext.mediaManager.musicMediaPlayerState
            |> deliverOnMainQueue).start(next: { [weak self] value in
                guard let self, let context = self.context else { return }
                let previous = self.state
                if case let (account, .state(state), _)? = value, account.id == context.account.id {
                    self.state = state
                } else {
                    self.state = nil
                }
                let current = self.state
                if previous?.playerIndex != current?.playerIndex
                    || previous?.status.seekId != current?.status.seekId
                    || previous?.status.status != current?.status.status
                    || previous?.status.baseRate != current?.status.baseRate
                    || previous?.status.duration != current?.status.duration
                    || previous?.item.stableId != current?.item.stableId {
                    self.update()
                }
            }))
            let primaryAccount = context.sharedContext.activeAccountContexts
            |> map { $0.primary?.account.id }
            |> distinctUntilChanged
            self.visibility.set((combineLatest(context.sharedContext.applicationBindings.applicationInForeground |> distinctUntilChanged, primaryAccount)
            |> filter { inForeground, _ in inForeground }
            |> deliverOnMainQueue).start(next: { [weak self] _ in
                self?.update()
            }))
        }
    }

    deinit {
        self.playback.dispose()
        self.artwork.dispose()
        self.visibility.dispose()
        self.channelLookup.dispose()
        self.timer?.invalidate()
        if let observer = self.observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    private func currentTrack(context: AccountContext) -> (SidegramListeningPresence.Track, FileMediaReference)? {
        guard SidegramListeningPresence.isEnabled(for: context.account.peerId),
              let state = self.state,
              case .playing = state.status.status,
              case let .music(title, artist, _, _, _)? = state.item.displayData,
              case let .telegramFile(reference, isCopyProtected, isViewOnce)? = state.item.playbackData?.source,
              !isCopyProtected, !isViewOnce else { return nil }

        let name = String((title ?? reference.media.fileName ?? "").trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.prefix(120))
        let performer = String((artist ?? "").unicodeScalars.prefix(120))
        let status = state.status
        let rate = status.baseRate
        let elapsed = status.generationTimestamp > 0 ? max(0, CACurrentMediaTime() - status.generationTimestamp) : 0
        let position = max(0, status.timestamp + elapsed * rate)
        guard !name.isEmpty, status.duration.isFinite, status.duration <= 86400, position.isFinite, position < status.duration,
              rate >= 0.25, rate <= 4 else { return nil }

        var sourceId: MessageId?
        if case let .message(message, _) = reference, let id = message.id {
            if message.isSecret == true || id.peerId.namespace == Namespaces.Peer.SecretChat {
                return nil
            }
            if id.peerId.namespace == Namespaces.Peer.CloudChannel && id.namespace == Namespaces.Message.Cloud {
                sourceId = id
            }
        }
        let peerId = sourceId?.peerId
        if self.resolvedPeer != peerId {
            self.resolvedPeer = peerId
            self.channelName = nil
            self.channelLookup.set(nil)
            if let peerId {
                self.channelLookup.set((context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
                |> deliverOnMainQueue).start(next: { [weak self] peer in
                    guard let self, self.resolvedPeer == peerId,
                          case let .channel(channel)? = peer, !channel.flags.contains(.copyProtectionEnabled),
                          let name = channel.addressName, !name.isEmpty else { return }
                    self.channelName = name
                    DispatchQueue.main.async { [weak self] in self?.update() }
                }))
            }
        }
        return (.init(title: name, artist: performer, position: position, duration: status.duration,
                      rate: rate, channel: self.channelName, messageId: self.channelName == nil ? nil : sourceId?.id), reference)
    }

    private func update() {
        guard let context = self.context else { return }
        let current = self.currentTrack(context: context)
        let fileId = current?.1.media.fileId
        if self.artworkFileId != fileId {
            self.artworkFileId = fileId
            self.cover = nil
            self.artwork.set(nil)
            if let (track, file) = current {
                self.artwork.set((self.loadArtwork(file, track.title, track.artist)
                |> deliverOnMainQueue).start(next: { [weak self] cover in
                    guard let self, self.artworkFileId == fileId, let cover, self.cover != cover else { return }
                    self.cover = cover
                    DispatchQueue.main.async { [weak self] in self?.update() }
                }))
            }
        }
        var track = current?.0
        track?.cover = self.cover
        let localTrack = track.flatMap { track in current.map { (track, $0.1) } }
        SidegramListeningPresence.updateLocalSnapshot(peerId: context.account.peerId, track: localTrack)
        if track != nil && self.timer == nil {
            let timer = Foundation.Timer(timeInterval: 4, repeats: true) { [weak self] _ in
                self?.update()
            }
            self.timer = timer
            RunLoop.main.add(timer, forMode: .common)
        } else if track == nil {
            self.timer?.invalidate()
            self.timer = nil
        }

        guard track != nil || self.hasPublished else { return }
        guard !self.requestInFlight else {
            self.pendingUpdate = true
            return
        }
        self.requestInFlight = true
        // A lost response can still mean the server stored the update.
        if track != nil {
            self.hasPublished = true
        }
        SidegramAppearanceSync.shared.writeListening(peerId: context.account.peerId, publisher: self.publisherId, track: track) { [weak self, weak context] needsConfirmation in
            guard let self else { return }
            self.requestInFlight = false
            if needsConfirmation, let context, SidegramListeningPresence.isEnabled(for: context.account.peerId) {
                let now = CACurrentMediaTime()
                if self.lastConfirmationAttempt.map({ now - $0 >= 300 }) ?? true {
                    self.lastConfirmationAttempt = now
                    SidegramAppearanceSync.shared.confirmAccount(context: context) { [weak self] success in
                        if success { self?.update() }
                    }
                }
            }
            if track == nil {
                self.hasPublished = false
            }
            if self.pendingUpdate {
                self.pendingUpdate = false
                self.update()
            }
        }
    }
}
