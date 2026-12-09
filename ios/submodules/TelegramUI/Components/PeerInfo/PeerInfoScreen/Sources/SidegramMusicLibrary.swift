import Foundation
import UIKit
import AccountContext
import Display
import ItemListUI
import PhotoResources
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import PeerMessagesMediaPlaylist
import PresentationDataUtils
import UniversalMediaPlayer

public final class SidegramMusicLibraryController: ItemListController {
    fileprivate let coverDisposables = DisposableSet()

    deinit {
        self.coverDisposables.dispose()
    }
}

private struct SidegramMusicTrack: ItemListNodeEntry {
    let index: Int
    let title: String
    let artist: String
    let file: FileMediaReference?
    let cover: UIImage?
    let duration: Int?
    let isPlaying: Bool
    var stableId: AnyHashable { self.file.map { AnyHashable($0.media.fileId) } ?? AnyHashable("empty") }
    var section: ItemListSectionId { 0 }

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.index < rhs.index }

    static func == (lhs: Self, rhs: Self) -> Bool {
        return lhs.stableId == rhs.stableId && lhs.index == rhs.index && lhs.title == rhs.title && lhs.artist == rhs.artist && lhs.cover === rhs.cover && lhs.duration == rhs.duration && lhs.isPlaying == rhs.isPlaying
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        guard let file = self.file else {
            return ItemListTextItem(presentationData: presentationData, text: .plain(self.title), sectionId: self.section)
        }
        let play = arguments as! (EngineMedia.Id) -> Void
        let size = CGSize(width: 52.0, height: 52.0)
        let bounds = CGRect(origin: .zero, size: size)
        let theme = presentationData.theme
        let image = UIGraphicsImageRenderer(size: size).image { context in
            UIBezierPath(roundedRect: bounds, cornerRadius: 8.0).addClip()
            if let cover = self.cover {
                cover.draw(in: bounds)
            } else {
                theme.list.itemBlocksBackgroundColor.setFill()
                context.fill(bounds)
                UIImage(systemName: "music.note")?.withTintColor(theme.list.itemAccentColor, renderingMode: .alwaysOriginal)
                    .draw(in: bounds.insetBy(dx: 16.0, dy: 16.0))
            }
            if self.isPlaying {
                UIColor.black.withAlphaComponent(0.42).setFill()
                context.fill(bounds)
                UIColor.white.setFill()
                for (index, height) in [10.0, 17.0, 13.0].enumerated() {
                    let bar = CGRect(x: 19.0 + CGFloat(index) * 6.0, y: (size.height - height) / 2.0, width: 3.0, height: height)
                    UIBezierPath(roundedRect: bar, cornerRadius: 1.5).fill()
                }
            }
        }
        let durationText = self.duration.map { "\($0 / 60):" + String(format: "%02d", $0 % 60) }
        let detail = [self.artist.isEmpty ? nil : self.artist, durationText].compactMap { $0 }.joined(separator: "\n")
        return ItemListDisclosureItem(
            presentationData: presentationData, systemStyle: .glass, icon: image,
            title: self.title, titleFont: .bold, label: detail, labelStyle: .multilineDetailText,
            sectionId: self.section, style: .plain, disclosureStyle: .none, noInsets: true, animateIconChanges: true,
            action: { play(file.media.fileId) }
        )
    }
}

public func sidegramMusicLibraryController(context: AccountContext) -> ViewController {
    let peerId = context.account.peerId
    let coverChanges = ValuePromise<Int>(0)
    var coverRevision = 0
    var covers: [EngineMedia.Id: UIImage] = [:]
    var requestedCovers = Set<EngineMedia.Id>()
    var openPlayer: ((EngineMedia.Id) -> Void)?
    let musicState = context.sharedContext.mediaManager.musicMediaPlayerState
    let playingFile = musicState
    |> map { value -> EngineMedia.Id? in
        guard case let (account, .state(state), _)? = value, account.id == context.account.id,
              case .playing = state.status.status,
              case let .telegramFile(reference, _, _)? = state.item.playbackData?.source else {
            return nil
        }
        return reference.media.fileId
    }
    |> distinctUntilChanged
    let signal = combineLatest(context.sharedContext.presentationData, SidegramLocalMusic.updates(peerId: peerId), coverChanges.get(), playingFile)
    |> deliverOnMainQueue
    |> map { presentation, files, _, playingFile -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let presentationData = ItemListPresentationData(presentation)
        var entries = files.enumerated().map { index, reference -> SidegramMusicTrack in
            let file = reference.media
            var title = file.fileName ?? "Аудио"
            var artist = ""
            var duration: Int?
            for attribute in file.attributes {
                if case let .Audio(_, audioDuration, audioTitle, performer, _) = attribute {
                    title = audioTitle.flatMap { $0.isEmpty ? nil : $0 } ?? title
                    artist = performer ?? ""
                    duration = max(0, audioDuration)
                    break
                }
            }
            return SidegramMusicTrack(index: index, title: title, artist: artist, file: reference, cover: covers[file.fileId], duration: duration, isPlaying: playingFile == file.fileId)
        }
        if entries.isEmpty {
            entries.append(SidegramMusicTrack(index: 0, title: "Сохранённых треков пока нет", artist: "", file: nil, cover: nil, duration: nil, isPlaying: false))
        }
        let action: (EngineMedia.Id) -> Void = { openPlayer?($0) }
        return (
            ItemListControllerState(presentationData: presentationData, title: .text("Музыка"), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentation.strings.Common_Back)),
            (ItemListNodeState(presentationData: presentationData, entries: entries, style: .plain, animateChanges: false), action)
        )
    }
    let controller = SidegramMusicLibraryController(context: context, state: signal)
    controller.visibleEntriesUpdated = { [weak controller] entries in
        guard let controller else { return }
        for entry in entries {
            guard let track = entry as? SidegramMusicTrack, let file = track.file,
                  requestedCovers.insert(file.media.fileId).inserted else { continue }
            let id = file.media.fileId
            let size = CGSize(width: 52, height: 52)
            let art = SidegramLocalMusic.albumArt(file: file, title: track.title, artist: track.artist)
            controller.coverDisposables.add((playerAlbumArt(engine: context.engine, fileReference: file, albumArt: art, thumbnail: true, drawPlaceholderWhenEmpty: false)
            |> map { draw in
                return draw(TransformImageArguments(corners: ImageCorners(radius: 7), imageSize: size, boundingSize: size, intrinsicInsets: .zero))?.generateImage()
            }
            |> filter { $0 != nil }
            |> take(1)
            |> deliverOnMainQueue).start(next: { [weak controller] image in
                guard controller != nil, let image else { return }
                covers[id] = image
                coverRevision += 1
                coverChanges.set(coverRevision)
            }))
        }
    }
    openPlayer = { [weak controller] fileId in
        guard let controller, let navigation = controller.navigationController as? NavigationController,
              let location = SidegramLocalMusic.playlist(peerId: peerId, selected: fileId),
              let trackId = location.messageId else { return }
        let _ = (musicState |> take(1) |> deliverOnMainQueue).startStandalone(next: { [weak controller, weak navigation] value in
            guard let controller, let navigation, controller.navigationController === navigation else { return }
            if case let (account, .state(state), _)? = value, account.id == context.account.id,
               case let .telegramFile(reference, _, _)? = state.item.playbackData?.source,
               reference.media.fileId == fileId {
                if case .paused = state.status.status {
                    context.sharedContext.mediaManager.playlistControl(.playback(.play), type: .music)
                }
            } else {
                context.sharedContext.mediaManager.setPlaylist((context, PeerMessagesMediaPlaylist(context: context, location: location, chatLocationContextHolder: nil)), type: .music, control: .playback(.play))
            }
            let player = context.sharedContext.makeOverlayAudioPlayerController(
                context: context, chatLocation: .peer(id: peerId), type: .music,
                initialMessageId: trackId, initialOrder: .regular, playlistLocation: location, parentNavigationController: navigation
            )
            player.navigationPresentation = .flatModal
            navigation.pushViewController(player)
        })
    }
    return controller
}

private struct SidegramMusicPreference: ItemListNodeEntry {
    let stableId: Int32
    let theme: PresentationTheme
    let title: String
    let value: Bool
    let enabled: Bool
    var preset: SidegramEqualizerPreset? = nil
    var animation: SidegramLyricsAnimation?
    var header = false
    var section: ItemListSectionId = 0

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.stableId == rhs.stableId && lhs.theme === rhs.theme && lhs.title == rhs.title && lhs.value == rhs.value && lhs.enabled == rhs.enabled && lhs.preset == rhs.preset && lhs.animation == rhs.animation && lhs.header == rhs.header && lhs.section == rhs.section
    }
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.stableId < rhs.stableId }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let action = arguments as! (Int32, Bool) -> Void
        if self.header {
            return ItemListSectionHeaderItem(presentationData: presentationData, text: self.title, sectionId: self.section)
        }
        if self.preset != nil || self.animation != nil {
            return ItemListCheckboxItem(presentationData: presentationData, systemStyle: .glass, title: self.title, style: .left, checked: self.value, zeroSeparatorInsets: false, sectionId: self.section, action: { action(self.stableId, true) })
        }
        return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: self.title, value: self.value, enabled: self.enabled, sectionId: self.section, style: .blocks, updated: { action(self.stableId, $0) })
    }
}

func sidegramMusicSettingsController(context: AccountContext) -> ViewController {
    let revision = ValuePromise<Int>(0)
    var generation = 0
    let options: [(SidegramMusicOption, String)] = [
        (.lyrics, "Показывать текст песни"),
        (.immersive, "Плеер с обложкой на фоне"),
        (.largeCover, "Большая обложка"), (.coverTint, "Цвет плеера из обложки"),
        (.equalizer, "Эквалайзер"), (.smoothTransition, "Плавный переход между треками"),
        (.miniPlayerLyrics, "Строки песни в мини-плеере")
    ]
    func refresh() {
        generation += 1
        revision.set(generation)
    }
    let signal = combineLatest(context.sharedContext.presentationData, revision.get())
    |> deliverOnMainQueue
    |> map { presentation, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let data = ItemListPresentationData(presentation)
        var entries: [SidegramMusicPreference] = []
        let presets: [(SidegramEqualizerPreset, String)] = [
            (.balanced, "Басы и высокие"), (.bass, "Больше баса"), (.treble, "Больше высоких")
        ]
        for (index, option) in options.enumerated() {
            let available = !SidegramMusicOption.immersive.enabled || (option.0 != .largeCover && option.0 != .coverTint)
            let id = Int32(index * 10)
            entries.append(SidegramMusicPreference(stableId: id, theme: presentation.theme, title: option.1, value: option.0.enabled && available, enabled: available))
            if option.0 == .equalizer && option.0.enabled {
                for (offset, preset) in presets.enumerated() {
                    entries.append(SidegramMusicPreference(stableId: id + Int32(offset + 1), theme: presentation.theme, title: preset.1, value: SidegramEqualizerPreset.selected == preset.0, enabled: true, preset: preset.0))
                }
            }
        }
        let surfaces: [(SidegramLyricsAnimation.Surface, String)] = [
            (.player, "Анимация текста в открытом плеере"),
            (.miniPlayer, "Анимация текста в мини-плеере")
        ]
        for (index, surface) in surfaces.enumerated() {
            let section = ItemListSectionId(index + 1)
            let id = Int32(100 + index * 10)
            entries.append(SidegramMusicPreference(stableId: id, theme: presentation.theme, title: surface.1, value: false, enabled: true, header: true, section: section))
            for animation in surface.0.options {
                entries.append(SidegramMusicPreference(stableId: id + Int32(animation.rawValue), theme: presentation.theme, title: animation.title, value: surface.0.animation == animation, enabled: true, animation: animation, section: section))
            }
        }
        let action: (Int32, Bool) -> Void = { id, enabled in
            guard let entry = entries.first(where: { $0.stableId == id }) else { return }
            if let preset = entry.preset {
                SidegramEqualizerPreset.selected = preset
            } else if let animation = entry.animation {
                let surface = surfaces[Int(entry.section) - 1].0
                surface.animation = animation
            } else if !entry.header {
                options[Int(id / 10)].0.enabled = enabled
            }
            refresh()
        }
        return (
            ItemListControllerState(presentationData: data, title: .text("Настройки музыки"), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentation.strings.Common_Back)),
            (ItemListNodeState(presentationData: data, entries: entries, style: .blocks, animateChanges: false), action)
        )
    }
    return ItemListController(context: context, state: signal)
}
