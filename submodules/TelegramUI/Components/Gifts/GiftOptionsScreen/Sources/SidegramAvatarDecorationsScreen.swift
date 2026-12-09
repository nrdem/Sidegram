import Foundation
import UIKit
import Display
import AccountContext
import SwiftSignalKit
import TelegramPresentationData
import ItemListUI
import AvatarNode
import AsyncDisplayKit
import TelegramCore
import PresentationDataUtils

private enum SidegramAvatarDecorationsEntry: ItemListNodeEntry {
    case header(PresentationTheme, String)
    case decorations(PresentationTheme, Int32, [SidegramAvatarDecoration], String?, EnginePeer?)
    case animation(PresentationTheme, Bool)
    case remove(PresentationTheme)
    case savedMessages(PresentationTheme, Bool)
    case info(PresentationTheme, String)

    var section: ItemListSectionId {
        switch self {
        case .header, .decorations: return 0
        case .animation, .remove, .savedMessages: return 1
        case .info: return 2
        }
    }

    var stableId: Int32 {
        switch self {
        case .header: return 0
        case let .decorations(_, row, _, _, _): return row + 1
        case .animation: return 99
        case .remove: return 100
        case .savedMessages: return 101
        case .info: return 102
        }
    }

    static func ==(lhs: SidegramAvatarDecorationsEntry, rhs: SidegramAvatarDecorationsEntry) -> Bool {
        switch lhs {
        case let .header(lhsTheme, lhsText):
            if case let .header(rhsTheme, rhsText) = rhs { return lhsTheme === rhsTheme && lhsText == rhsText }
        case let .decorations(theme, row, decorations, selected, peer):
            if case let .decorations(otherTheme, otherRow, otherDecorations, otherSelected, otherPeer) = rhs {
                return theme === otherTheme && row == otherRow && decorations == otherDecorations && selected == otherSelected && peer == otherPeer
            }
        case let .animation(lhsTheme, lhsEnabled):
            if case let .animation(rhsTheme, rhsEnabled) = rhs { return lhsTheme === rhsTheme && lhsEnabled == rhsEnabled }
        case let .remove(lhsTheme):
            if case let .remove(rhsTheme) = rhs { return lhsTheme === rhsTheme }
        case let .savedMessages(lhsTheme, lhsEnabled):
            if case let .savedMessages(rhsTheme, rhsEnabled) = rhs { return lhsTheme === rhsTheme && lhsEnabled == rhsEnabled }
        case let .info(lhsTheme, lhsText):
            if case let .info(rhsTheme, rhsText) = rhs { return lhsTheme === rhsTheme && lhsText == rhsText }
        }
        return false
    }

    static func <(lhs: SidegramAvatarDecorationsEntry, rhs: SidegramAvatarDecorationsEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        switch self {
        case let .header(_, text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .decorations(theme, _, decorations, selected, peer):
            let arguments = arguments as! SidegramAvatarDecorationsArguments
            return SidegramDecorationRow(theme: theme, decorations: decorations, selected: selected, peer: peer, context: arguments.context, apply: arguments.applyDecoration)
        case let .animation(_, enabled):
            let arguments = arguments as! SidegramAvatarDecorationsArguments
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: "Анимация украшений", value: enabled, enabled: true, sectionId: self.section, style: .blocks, updated: arguments.setAnimation)
        case .remove:
            let arguments = arguments as! SidegramAvatarDecorationsArguments
            return ItemListActionItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: "Снять украшение",
                kind: .generic,
                alignment: .natural,
                sectionId: self.section,
                style: .blocks,
                action: arguments.removeDecoration
            )
        case let .savedMessages(_, enabled):
            let arguments = arguments as! SidegramAvatarDecorationsArguments
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: "Украшение в Избранном", value: enabled, enabled: true, sectionId: self.section, style: .blocks, updated: arguments.setSavedMessages)
        case let .info(_, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        }
    }
}

private final class SidegramAvatarDecorationsArguments {
    let context: AccountContext
    let applyDecoration: (String) -> Void
    let removeDecoration: () -> Void
    let setSavedMessages: (Bool) -> Void
    let setAnimation: (Bool) -> Void

    init(context: AccountContext, applyDecoration: @escaping (String) -> Void, removeDecoration: @escaping () -> Void, setSavedMessages: @escaping (Bool) -> Void, setAnimation: @escaping (Bool) -> Void) {
        self.context = context
        self.applyDecoration = applyDecoration
        self.removeDecoration = removeDecoration
        self.setSavedMessages = setSavedMessages
        self.setAnimation = setAnimation
    }
}

public func sidegramAvatarDecorationGridRow(theme: PresentationTheme, decorations: [SidegramAvatarDecoration], selected: String?, peer: EnginePeer?, context: AccountContext, apply: @escaping (String) -> Void) -> ListViewItem {
    return SidegramDecorationRow(theme: theme, decorations: decorations, selected: selected, peer: peer, context: context, apply: apply)
}

private final class SidegramDecorationRow: ListViewItem {
    var neighborDescriptor: AnyEquatable { .noNeighborInfluence }
    let theme: PresentationTheme
    let decorations: [SidegramAvatarDecoration]
    let selected: String?
    let peer: EnginePeer?
    let context: AccountContext
    let apply: (String) -> Void

    init(theme: PresentationTheme, decorations: [SidegramAvatarDecoration], selected: String?, peer: EnginePeer?, context: AccountContext, apply: @escaping (String) -> Void) {
        self.theme = theme
        self.decorations = decorations
        self.selected = selected
        self.peer = peer
        self.context = context
        self.apply = apply
    }

    private func layout(_ params: ListViewItemLayoutParams) -> ListViewItemNodeLayout {
        let side = max(0, floor((params.width - params.leftInset - params.rightInset - 52) / 3))
        return ListViewItemNodeLayout(contentSize: CGSize(width: params.width, height: side + 10), insets: .zero)
    }

    func nodeConfiguredForParams(async: @escaping (@escaping () -> Void) -> Void, params: ListViewItemLayoutParams, synchronousLoads: Bool, neighbors: ListViewItemNeighbors, completion: @escaping (ListViewItemNode, @escaping () -> (Signal<Void, NoError>?, (ListViewItemApply) -> Void)) -> Void) {
        Queue.mainQueue().async {
            let node = SidegramDecorationRowNode()
            let layout = self.layout(params)
            node.contentSize = layout.contentSize
            node.insets = layout.insets
            completion(node, { (nil, { _ in node.update(item: self, params: params, height: layout.contentSize.height) }) })
        }
    }

    func updateNode(async: @escaping (@escaping () -> Void) -> Void, node: @escaping () -> ListViewItemNode, params: ListViewItemLayoutParams, neighbors: ListViewItemNeighbors, animation: ListViewItemUpdateAnimation, completion: @escaping (ListViewItemNodeLayout, @escaping (ListViewItemApply) -> Void) -> Void) {
        Queue.mainQueue().async {
            guard let node = node() as? SidegramDecorationRowNode else { return }
            let layout = self.layout(params)
            completion(layout, { _ in node.update(item: self, params: params, height: layout.contentSize.height) })
        }
    }
}

private final class SidegramDecorationRowNode: ListViewItemNode {
    private final class Tile: UIButton {
        let avatar = AvatarNode(font: avatarPlaceholderFont(size: 22))
        let decoration = UIImageView()
        private let hiddenDecorationHost = ASDisplayNode()
        var apply: (() -> Void)?

        init() {
            super.init(frame: .zero)
            self.layer.cornerRadius = 16
            self.avatar.view.isUserInteractionEnabled = false
            self.addSubview(self.avatar.view)
            self.addSubview(self.decoration)
            self.decoration.isUserInteractionEnabled = false
            self.decoration.contentMode = .scaleAspectFit
            self.hiddenDecorationHost.isHidden = true
            self.avatar.addSubnode(self.hiddenDecorationHost)
            _ = self.avatar.hostSidegramDecoration(in: self.hiddenDecorationHost)
            self.addTarget(self, action: #selector(self.tapped), for: .touchUpInside)
        }

        required init?(coder: NSCoder) { fatalError() }

        @objc private func tapped() { self.apply?() }
    }

    private let tiles = (0..<3).map { _ in Tile() }

    init() {
        super.init(layerBacked: false)
        for tile in self.tiles { self.view.addSubview(tile) }
    }

    func update(item: SidegramDecorationRow, params: ListViewItemLayoutParams, height: CGFloat) {
        let side = height - 10
        let avatarSide = floor(side * 0.59)
        let avatarSize = CGSize(width: avatarSide, height: avatarSide)
        for (index, tile) in self.tiles.enumerated() {
            guard item.decorations.indices.contains(index) else {
                tile.isHidden = true
                continue
            }
            let decoration = item.decorations[index]
            let selected = item.selected == decoration.id
            tile.isHidden = false
            tile.frame = CGRect(x: params.leftInset + 16 + CGFloat(index) * (side + 10), y: 0, width: side, height: side)
            tile.backgroundColor = item.theme.list.itemBlocksBackgroundColor
            tile.layer.borderWidth = selected ? 2 : 0
            tile.layer.borderColor = item.theme.list.itemAccentColor.cgColor
            tile.accessibilityLabel = decoration.title
            tile.accessibilityTraits = selected ? [.button, .selected] : .button
            tile.apply = { item.apply(decoration.id) }
            tile.avatar.setPeer(context: item.context, theme: item.theme, peer: item.peer, displayDimensions: avatarSize)
            tile.avatar.frame = CGRect(x: (side - avatarSide) / 2, y: (side - avatarSide) / 2, width: avatarSide, height: avatarSide)
            tile.avatar.updateSize(size: avatarSize)
            tile.decoration.frame = tile.avatar.frame.insetBy(dx: -avatarSide * 0.1, dy: -avatarSide * 0.1)
            tile.decoration.image = SidegramAvatarDecoration.image(for: decoration.id)
        }
    }
}

public func sidegramAvatarDecorationsController(context: AccountContext) -> ViewController {
    let peerId = context.account.peerId.toInt64()
    let sidegramAvatarDecorationKey = SidegramAvatarDecoration.selectionKey(peerId: peerId)
    let savedMessagesPromise = ValuePromise(!SidegramAvatarDecoration.hidesInSavedMessages(peerId: peerId))
    let animationPromise = ValuePromise(SidegramAvatarDecoration.animationEnabled(peerId: peerId), ignoreRepeated: true)
    let selectedDecorationPromise = ValuePromise<String?>(UserDefaults.standard.string(forKey: sidegramAvatarDecorationKey))
    let arguments = SidegramAvatarDecorationsArguments(context: context, applyDecoration: { id in
        SidegramAppearanceSync.shared.withAppearanceSubscription(context: context) {
            UserDefaults.standard.set(id, forKey: sidegramAvatarDecorationKey)
            selectedDecorationPromise.set(id)
            NotificationCenter.default.post(name: SidegramAvatarDecoration.changed, object: nil)
            SidegramAppearanceSync.shared.publish(context: context)
        }
    }, removeDecoration: {
        UserDefaults.standard.removeObject(forKey: sidegramAvatarDecorationKey)
        selectedDecorationPromise.set(nil)
        NotificationCenter.default.post(name: SidegramAvatarDecoration.changed, object: nil)
        SidegramAppearanceSync.shared.publish(context: context)
    }, setSavedMessages: { enabled in
        SidegramAvatarDecoration.setHidesInSavedMessages(!enabled, peerId: peerId)
        savedMessagesPromise.set(enabled)
    }, setAnimation: { enabled in
        SidegramAvatarDecoration.setAnimationEnabled(enabled, peerId: peerId)
        animationPromise.set(enabled)
    })
    let selfPeer = context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.Peer(id: context.account.peerId))
    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, selectedDecorationPromise.get(), savedMessagesPromise.get(), animationPromise.get(), selfPeer)
    |> map { presentationData, selectedDecorationId, savedMessagesEnabled, animationEnabled, peer -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let entries: [SidegramAvatarDecorationsEntry] = [
            .header(presentationData.theme, "УКРАШЕНИЯ АВАТАРА")
        ] + stride(from: 0, to: SidegramAvatarDecoration.catalog.count, by: 3).map { start in
            let end = min(start + 3, SidegramAvatarDecoration.catalog.count)
            return .decorations(presentationData.theme, Int32(start / 3), Array(SidegramAvatarDecoration.catalog[start..<end]), selectedDecorationId, peer)
        } + [
            .animation(presentationData.theme, animationEnabled),
            .remove(presentationData.theme),
            .savedMessages(presentationData.theme, savedMessagesEnabled),
            .info(presentationData.theme, "При выключенной анимации на аватаре показан первый кадр украшения. Здесь они работают только локально в Sidegram: выбор не отправляет сообщение, платёж или изменение профиля в Telegram.")
        ]
        let controllerState = ItemListControllerState(
            presentationData: ItemListPresentationData(presentationData),
            title: .text("Украшения"),
            leftNavigationButton: nil,
            rightNavigationButton: nil,
            backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back)
        )
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, animateChanges: false)
        return (controllerState, (listState, arguments))
    }
    return ItemListController(context: context, state: signal)
}
