import Foundation
import UIKit
import QuartzCore
import AsyncDisplayKit
import Display
import AccountContext
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramUIPreferences
import PhotoResources
import PeerMessagesMediaPlaylist
import UniversalMediaPlayer

private struct ListeningSource: Equatable {
    let channel: String
    let messageId: Int32

    init?(_ track: SidegramListeningPresence.Track?) {
        guard let channel = track?.channel, let messageId = track?.messageId else { return nil }
        self.channel = channel
        self.messageId = messageId
    }

    func resolve(context: AccountContext) -> Signal<FileMediaReference?, NoError> {
        context.engine.peers.resolvePeerByName(name: self.channel, referrer: nil)
        |> filter { result in
            if case .result = result { return true }
            return false
        }
        |> take(1)
        |> mapToSignal { result -> Signal<FileMediaReference?, NoError> in
            guard case let .result(.channel(channel)?) = result, !channel.flags.contains(.copyProtectionEnabled),
                  channel.addressName?.lowercased() == self.channel.lowercased()
                    || channel.usernames.contains(where: { $0.username.lowercased() == self.channel.lowercased() }) else { return .single(nil) }
            let id = EngineMessage.Id(peerId: channel.id, namespace: Namespaces.Message.Cloud, id: self.messageId)
            return context.engine.messages.getMessagesLoadIfNecessary([id], strategy: .cloud(skipLocal: true))
            |> filter { result in
                if case .result = result { return true }
                return false
            }
            |> map { result -> FileMediaReference? in
                guard case let .result(messages) = result, let message = messages.first(where: { $0.id == id }),
                      !message.isCopyProtected(), !message.containsSecretMedia,
                      let data = MessageMediaPlaylistItem(message: message, isSavedMusic: false).playbackData,
                      data.type == .music,
                      case let .telegramFile(file, false, false) = data.source else { return nil }
                return file
            }
            |> take(1)
            |> `catch` { _ in .single(nil) }
        }
        |> timeout(12, queue: .mainQueue(), alternate: .single(nil))
        |> deliverOnMainQueue
    }
}

final class SidegramListeningProfileState {
    private(set) var snapshot: SidegramListeningPresence.Snapshot?
    private var timer: Foundation.Timer?
    private var reading = false
    private var refresh: (() -> Void)?
    private var invalidation = 0

    func observe(peerId: EnginePeer.Id, useLocalPlayback: Bool = false, layoutChanged: (() -> Void)? = nil, changed: (() -> Void)? = nil) {
        self.stop()
        let invalidation = self.invalidation
        let apply: (SidegramListeningPresence.Snapshot?) -> Void = { [weak self] snapshot in
            guard let self, self.invalidation == invalidation else { return }
            let previousArtworkId = self.snapshot?.localArtworkFile?.media.fileId
            let previous = self.snapshot?.track
            let wasActive = self.snapshot?.isActive == true
            self.snapshot = snapshot
            if wasActive != (snapshot?.isActive == true) || previous?.title != snapshot?.track.title
                || previous?.artist != snapshot?.track.artist
                || previous?.cover != snapshot?.track.cover
                || previousArtworkId != snapshot?.localArtworkFile?.media.fileId
                || ListeningSource(previous) != ListeningSource(snapshot?.track) {
                layoutChanged?()
            }
            changed?()
        }
        let tick: (Foundation.Timer?) -> Void = { [weak self] _ in
            guard let self, self.invalidation == invalidation else { return }
            if useLocalPlayback, let snapshot = SidegramListeningPresence.localSnapshot(for: peerId) {
                apply(snapshot)
                return
            }
            if self.snapshot?.isActive == false { apply(nil) }
            guard !self.reading else { return }
            self.reading = true
            SidegramAppearanceSync.shared.readListening(peerId: peerId) { [weak self] result in
                guard let self, self.invalidation == invalidation else { return }
                self.reading = false
                if useLocalPlayback, let local = SidegramListeningPresence.localSnapshot(for: peerId) {
                    apply(local)
                } else if case let .success(snapshot) = result {
                    apply(snapshot)
                }
            }
        }
        let timer = Foundation.Timer(timeInterval: 2, repeats: true) { tick($0) }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
        self.refresh = { tick(nil) }
        tick(nil)
    }

    func refreshIfObserving() {
        self.refresh?()
    }

    func stop() {
        self.invalidation += 1
        self.timer?.invalidate()
        self.timer = nil
        self.reading = false
        self.refresh = nil
        self.snapshot = nil
    }

    deinit {
        self.timer?.invalidate()
    }
}

final class PeerInfoScreenListeningItem: PeerInfoScreenItem {
    let id: AnyHashable = "sidegram_listening"
    let state: SidegramListeningProfileState
    let peerId: EnginePeer.Id

    init(state: SidegramListeningProfileState, peerId: EnginePeer.Id) {
        self.state = state
        self.peerId = peerId
    }

    func node() -> PeerInfoScreenItemNode {
        PeerInfoScreenListeningItemNode()
    }
}

private final class PeerInfoScreenListeningItemNode: PeerInfoScreenItemNode {
    private let card = ListeningTrackView()
    private var state: SidegramListeningProfileState?
    private var timer: Foundation.Timer?

    override func didLoad() {
        super.didLoad()
        self.view.addSubview(self.card)
    }

    override func didEnterHierarchy() {
        super.didEnterHierarchy()
        self.timer?.invalidate()
        self.timer = Foundation.Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.card.updateProgress(self.state?.snapshot)
        }
    }

    override func didExitHierarchy() {
        super.didExitHierarchy()
        self.timer?.invalidate()
        self.timer = nil
    }

    override func update(context: AccountContext, width: CGFloat, safeInsets: UIEdgeInsets, presentationData: PresentationData, item: PeerInfoScreenItem, topItem: PeerInfoScreenItem?, bottomItem: PeerInfoScreenItem?, hasCorners: Bool, transition: ContainedViewLayoutTransition) -> CGFloat {
        guard let item = item as? PeerInfoScreenListeningItem else { return 0 }
        self.state = item.state
        let inset = 12 + safeInsets.left
        self.card.frame = CGRect(x: inset, y: 5, width: max(0, width - inset - 12 - safeInsets.right), height: 128)
        self.card.update(context: context, theme: presentationData.theme, snapshot: item.state.snapshot, allowsOpen: item.peerId != context.account.peerId)
        self.card.open = { [weak context, weak state = item.state, peerId = item.peerId] in
            guard let context, let snapshot = state?.snapshot, snapshot.isActive,
                  ListeningSource(snapshot.track) != nil else { return }
            let controller = ListeningFollowerController(context: context, peerId: peerId, snapshot: snapshot, theme: presentationData.theme)
            context.sharedContext.applicationBindings.presentNativeController(UINavigationController(rootViewController: controller))
        }
        return 138
    }
}

private final class ListeningTrackView: UIView {
    private let heading = UILabel()
    private let titleLabel = UILabel()
    private let artist = UILabel()
    private let elapsed = UILabel()
    private let total = UILabel()
    private let progress = UIProgressView(progressViewStyle: .default)
    private let cover = UIImageView()
    private let arrow = UIImageView(image: UIImage(systemName: "chevron.right"))
    private let button = UIButton(type: .custom)
    private let artwork = MetaDisposable()
    private var artworkSource: ListeningSource?
    private var artworkTitle: String?
    private var artworkArtist: String?
    private var publishedCover: Data?
    private var artworkFileId: EngineMedia.Id?
    var open: (() -> Void)?

    init() {
        super.init(frame: .zero)
        self.layer.cornerRadius = 13
        self.heading.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        self.heading.textAlignment = .left
        self.heading.text = "Слушает сейчас"
        self.titleLabel.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        self.artist.font = UIFont.systemFont(ofSize: 14)
        self.elapsed.font = UIFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        self.total.font = self.elapsed.font
        self.total.textAlignment = .right
        self.cover.contentMode = .scaleAspectFit
        self.cover.layer.cornerRadius = 8
        self.cover.clipsToBounds = true
        self.arrow.contentMode = .scaleAspectFit
        for view in [self.heading, self.titleLabel, self.artist, self.elapsed, self.total, self.progress, self.cover, self.arrow, self.button] {
            self.addSubview(view)
        }
        self.button.addTarget(self, action: #selector(self.tapped), for: .touchUpInside)
        self.button.accessibilityHint = "Слушать вместе"
    }

    required init?(coder: NSCoder) { preconditionFailure("init(coder:) has not been implemented") }

    deinit { self.artwork.dispose() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = self.bounds.width
        self.heading.frame = CGRect(x: 4, y: 9, width: max(0, width - 16), height: 17)
        self.cover.frame = CGRect(x: 12, y: 31, width: 52, height: 52)
        self.titleLabel.frame = CGRect(x: 74, y: 33, width: max(0, width - 106), height: 24)
        self.artist.frame = CGRect(x: 74, y: 56, width: max(0, width - 106), height: 21)
        self.arrow.frame = CGRect(x: width - 22, y: 48, width: 10, height: 16)
        self.progress.frame = CGRect(x: 12, y: 92, width: max(0, width - 24), height: 4)
        self.elapsed.frame = CGRect(x: 12, y: 102, width: 75, height: 16)
        self.total.frame = CGRect(x: width - 87, y: 102, width: 75, height: 16)
        self.button.frame = self.bounds
    }

    func update(context: AccountContext, theme: PresentationTheme, snapshot: SidegramListeningPresence.Snapshot?, allowsOpen: Bool = true) {
        let text = theme.list.itemPrimaryTextColor
        let secondary = theme.list.itemSecondaryTextColor
        let accent = theme.list.itemAccentColor
        self.backgroundColor = .clear
        self.cover.backgroundColor = accent.withAlphaComponent(0.11)
        self.cover.tintColor = accent
        self.progress.tintColor = accent
        self.progress.trackTintColor = text.withAlphaComponent(0.12)
        self.heading.textColor = secondary
        self.titleLabel.textColor = text
        self.artist.textColor = secondary
        self.elapsed.textColor = secondary
        self.total.textColor = secondary
        self.arrow.tintColor = secondary
        self.titleLabel.text = snapshot?.track.title
        self.artist.text = snapshot?.track.artist
        let source = ListeningSource(snapshot?.track)
        self.button.isHidden = !allowsOpen || source == nil
        self.arrow.isHidden = self.button.isHidden
        self.button.accessibilityLabel = [self.heading.text, self.titleLabel.text, self.artist.text].compactMap { $0 }.joined(separator: ", ")
        self.updateProgress(snapshot)

        let track = snapshot?.track
        let localFile = snapshot?.localArtworkFile
        if self.publishedCover != track?.cover || self.artworkFileId != localFile?.media.fileId || self.artworkSource != source || self.artworkTitle != track?.title || self.artworkArtist != track?.artist || self.cover.image == nil {
            self.publishedCover = track?.cover
            self.artworkFileId = localFile?.media.fileId
            self.artworkSource = source
            self.artworkTitle = track?.title
            self.artworkArtist = track?.artist
            self.artwork.set(nil)
            self.cover.image = UIImage(systemName: "music.note")
            guard let track else { return }
            if let cover = track.cover, cover.count <= 1250, let image = UIImage(data: cover) {
                self.cover.image = image
                return
            }
            let loadArtwork: (FileMediaReference?) -> Signal<UIImage?, NoError> = { file in
                let art = SidegramLocalMusic.albumArt(file: file, title: track.title, artist: track.artist)
                let size = CGSize(width: 104, height: 104)
                return playerAlbumArt(engine: context.engine, fileReference: file, albumArt: art, thumbnail: true,
                                      drawPlaceholderWhenEmpty: false, attemptSynchronously: true)
                |> map { draw in
                    draw(TransformImageArguments(corners: ImageCorners(radius: 0), imageSize: size, boundingSize: size, intrinsicInsets: .zero))?.generateImage()
                }
                |> filter { $0 != nil }
                |> take(1)
            }
            let fileArtwork = (localFile.map { Signal<FileMediaReference?, NoError>.single($0) }
                ?? source?.resolve(context: context) ?? .single(nil))
            |> mapToSignal { file -> Signal<UIImage?, NoError> in
                guard let file else { return .single(nil) }
                return Signal { subscriber in
                    let fetch = fetchedMediaResource(
                        mediaBox: context.account.postbox.mediaBox, userLocation: .other, userContentType: .audio,
                        reference: file.resourceReference(file.media.resource)
                    ).start()
                    let image = loadArtwork(file).start(next: subscriber.putNext, completed: subscriber.putCompletion)
                    return ActionDisposable {
                        image.dispose()
                        fetch.dispose()
                    }
                }
            }
            let artwork = combineLatest(
                .single(nil) |> then(fileArtwork),
                .single(nil) |> then(loadArtwork(nil))
            )
            |> map { fileImage, fallback in fileImage ?? fallback }
            self.artwork.set((artwork |> deliverOnMainQueue).start(next: { [weak self] image in
                guard let self, self.artworkSource == source, self.artworkTitle == track.title,
                      self.artworkArtist == track.artist, self.artworkFileId == localFile?.media.fileId,
                      let image else { return }
                self.cover.image = image
            }))
        }
    }

    func updateProgress(_ snapshot: SidegramListeningPresence.Snapshot?) {
        let seconds = snapshot?.position ?? 0
        let duration = snapshot?.track.duration ?? 0
        self.progress.progress = Float(duration > 0 ? seconds / duration : 0)
        self.elapsed.text = Self.time(seconds)
        self.total.text = Self.time(duration)
    }

    private static func time(_ seconds: Double) -> String {
        let value = Int(seconds)
        return String(format: "%d:%02d", value / 60, value % 60)
    }

    @objc private func tapped() { self.open?() }
}

private final class ListeningFollowerController: UIViewController {
    private static var active: ListeningFollowerController?
    private let context: AccountContext
    private let peerId: EnginePeer.Id
    private let theme: PresentationTheme
    private let presence = SidegramListeningProfileState()
    private let card = ListeningTrackView()
    private let statusLabel = UILabel()
    private let trackLookup = MetaDisposable()
    private let playerStatus = MetaDisposable()
    private var source: ListeningSource?
    private var messageId: EngineMessage.Id?
    private var reachedPlayback = false
    private var status: MediaPlayerStatus?
    private var lastSeekAt = 0.0
    private var currentSnapshot: SidegramListeningPresence.Snapshot?
    private var timer: Foundation.Timer?

    init(context: AccountContext, peerId: EnginePeer.Id, snapshot: SidegramListeningPresence.Snapshot, theme: PresentationTheme) {
        self.context = context
        self.peerId = peerId
        self.theme = theme
        self.currentSnapshot = snapshot
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { preconditionFailure("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Слушаем вместе"
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(self.close))
        self.view.backgroundColor = self.theme.list.blocksBackgroundColor
        self.statusLabel.font = UIFont.systemFont(ofSize: 14)
        self.statusLabel.textColor = self.theme.list.itemSecondaryTextColor
        self.statusLabel.textAlignment = .center
        self.statusLabel.numberOfLines = 0
        for view in [self.card, self.statusLabel] {
            self.view.addSubview(view)
            view.translatesAutoresizingMaskIntoConstraints = false
        }
        let safe = self.view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            self.card.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 16),
            self.card.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -16),
            self.card.topAnchor.constraint(equalTo: safe.topAnchor, constant: 12),
            self.card.heightAnchor.constraint(equalToConstant: 128),
            self.statusLabel.topAnchor.constraint(equalTo: self.card.bottomAnchor, constant: 14),
            self.statusLabel.leadingAnchor.constraint(equalTo: self.card.leadingAnchor),
            self.statusLabel.trailingAnchor.constraint(equalTo: self.card.trailingAnchor)
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard Self.active !== self else { return }
        Self.active?.finish()
        Self.active = self
        self.apply(self.currentSnapshot)
        self.presence.observe(peerId: self.peerId, changed: { [weak self] in
            guard let self else { return }
            self.apply(self.presence.snapshot)
        })
        self.timer = Foundation.Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.currentSnapshot?.isActive == false {
                self.apply(nil)
            }
            self.card.updateProgress(self.currentSnapshot)
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if self.messageId == nil {
            self.finish()
        }
    }

    deinit {
        self.trackLookup.dispose()
        self.playerStatus.dispose()
        self.timer?.invalidate()
    }

    private func finish() {
        self.presence.stop()
        self.timer?.invalidate()
        self.timer = nil
        self.stopPlayer(stopAudio: false)
        self.source = nil
        if Self.active === self {
            Self.active = nil
        }
    }

    private func stopPlayer(stopAudio: Bool = true) {
        self.trackLookup.set(nil)
        self.playerStatus.set(nil)
        if stopAudio, self.messageId != nil, self.reachedPlayback {
            self.context.sharedContext.mediaManager.setPlaylist(nil, type: .music, control: .playback(.pause))
        }
        self.messageId = nil
        self.reachedPlayback = false
        self.status = nil
    }

    private func apply(_ snapshot: SidegramListeningPresence.Snapshot?) {
        self.currentSnapshot = snapshot?.isActive == true ? snapshot : nil
        self.card.update(context: self.context, theme: self.theme, snapshot: self.currentSnapshot, allowsOpen: false)
        self.card.isHidden = self.currentSnapshot == nil
        let source = ListeningSource(self.currentSnapshot?.track)
        guard let source else {
            self.stopPlayer()
            self.source = nil
            self.statusLabel.text = self.currentSnapshot == nil ? "Пользователь сейчас ничего не слушает" : "Этот трек недоступен для совместного прослушивания"
            if self.viewIfLoaded?.window == nil { self.finish() }
            return
        }
        if self.source == source {
            self.synchronize()
            return
        }
        self.stopPlayer()
        self.source = source
        self.statusLabel.text = "Загружаем трек…"
        self.trackLookup.set(source.resolve(context: self.context).start(next: { [weak self] file in
            guard let self, self.source == source, let latest = self.currentSnapshot, latest.isActive else { return }
            guard let file, case let .message(message, _) = file, let id = message.id else {
                self.statusLabel.text = "Этот трек недоступен для совместного прослушивания"
                if self.viewIfLoaded?.window == nil { self.finish() }
                return
            }
            let manager = self.context.sharedContext.mediaManager
            let playlist = PeerMessagesMediaPlaylist(context: self.context, location: .singleMessage(id), chatLocationContextHolder: nil)
            self.messageId = id
            self.statusLabel.text = nil
            self.lastSeekAt = CACurrentMediaTime()
            manager.setPlaylist((self.context, playlist), type: .music, control: .seek(latest.position))
            self.playerStatus.set((manager.musicMediaPlayerState
            |> deliverOnMainQueue).start(next: { [weak self] value in
                guard let self, self.messageId == id else { return }
                if case let (account, .state(state), _)? = value,
                   account.id == self.context.account.id,
                   let location = state.playlistLocation as? PeerMessagesPlaylistLocation,
                   case let .singleMessage(playingId) = location, playingId == id {
                    self.reachedPlayback = true
                    self.status = state.status
                    self.synchronize()
                } else if self.reachedPlayback {
                    if case .loading? = value?.1 { return }
                    self.finish()
                }
            }))
        }))
    }

    private func synchronize() {
        guard self.messageId != nil, let snapshot = self.currentSnapshot, let status = self.status,
              case .playing = status.status else { return }
        let manager = self.context.sharedContext.mediaManager
        let now = CACurrentMediaTime()
        if abs(status.baseRate - snapshot.track.rate) >= 0.001 {
            manager.playlistControl(.setBaseRate(AudioPlaybackRate(snapshot.track.rate)), type: .music)
        }
        if now - self.lastSeekAt >= 2 && abs(SidegramLyrics.position(for: status) - snapshot.position) > 0.8 {
            self.lastSeekAt = now
            manager.playlistControl(.seek(snapshot.position), type: .music)
        }
    }

    @objc private func close() { self.dismiss(animated: true) }
}
