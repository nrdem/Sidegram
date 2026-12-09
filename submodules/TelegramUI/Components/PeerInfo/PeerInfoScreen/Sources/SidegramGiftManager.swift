import Foundation
import UIKit
import AsyncDisplayKit
import Display
import AccountContext
import TelegramCore
import TelegramPresentationData
import PresentationDataUtils
import SwiftSignalKit
import ComponentFlow
import GiftItemComponent
import EntityKeyboard
import EmojiStatusSelectionComponent
import EmojiTextAttachmentView
import TextFormat

private struct SidegramGiftPreset: Codable {
    let name: String
    let emojiId: Int64
    let visibleGifts: Set<StarGiftReference>
}

private final class SidegramGiftCell: UICollectionViewCell {
    let component = ComponentView<Empty>()
    var giftReference: StarGiftReference?

    override func prepareForReuse() {
        super.prepareForReuse()
        self.giftReference = nil
    }
}

final class SidegramGiftManager: ViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private typealias Gift = ProfileGiftsContext.State.StarGift

    private let context: AccountContext
    private let gifts: ProfileGiftsContext
    private let presetsOnly: Bool
    private let giftsChanged: () -> Void
    private let presentationData: PresentationData
    private let content = UIStackView()
    private let search = UISearchBar()
    private let grid = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout())
    private let controls = UIStackView()
    private let presetRows = UIStackView()
    private let status = UILabel()
    private var state: ProfileGiftsContext.State?
    private var stateDisposable: Disposable?
    private var emojiDisposable: Disposable?
    private var emojiFiles: [Int64: TelegramMediaFile] = [:]
    private var selected = Set<StarGiftReference>()
    private var visible: [Gift] = []
    private var isWorking = false
    private var selectAllPending = false

    private var presetKey: String {
        "Sidegram.GiftVisibilityPresets.\(self.context.account.peerId.toInt64())"
    }

    private var presets: [SidegramGiftPreset] {
        guard let data = UserDefaults.standard.data(forKey: self.presetKey) else { return [] }
        return (try? JSONDecoder().decode([SidegramGiftPreset].self, from: data)) ?? []
    }

    init(context: AccountContext, presetsOnly: Bool = false, giftsChanged: @escaping () -> Void = {}) {
        self.context = context
        self.gifts = ProfileGiftsContext(account: context.account, peerId: context.account.peerId)
        self.presetsOnly = presetsOnly
        self.giftsChanged = giftsChanged
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.presentationData = presentationData
        super.init(navigationBarPresentationData: NavigationBarPresentationData(presentationData: presentationData))
        self.navigationPresentation = .modal
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(title: "___close", style: .plain, target: self, action: #selector(self.close))
        self.navigationItem.leftBarButtonItem?.accessibilityLabel = "Закрыть"
        self.title = presetsOnly ? "Пресеты подарков" : "Менеджер подарков"
        if !presetsOnly {
            self.navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Выбрать все", style: .plain, target: self, action: #selector(self.selectAllGifts))
        }
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func close() {
        self.dismiss()
    }

    deinit {
        self.stateDisposable?.dispose()
        self.emojiDisposable?.dispose()
    }

    override func loadDisplayNode() {
        self.displayNode = ASDisplayNode()
        self.displayNode.backgroundColor = self.presentationData.theme.list.blocksBackgroundColor
        self.displayNodeDidLoad()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        let theme = self.presentationData.theme
        self.view.overrideUserInterfaceStyle = theme.overallDarkAppearance ? .dark : .light
        self.content.axis = .vertical
        self.content.spacing = 8
        self.view.addSubview(self.content)
        self.status.font = .preferredFont(forTextStyle: .footnote)
        self.status.textColor = theme.list.itemSecondaryTextColor
        self.status.textAlignment = .center
        self.status.numberOfLines = 0

        if self.presetsOnly {
            let scroll = UIScrollView()
            self.presetRows.axis = .vertical
            self.presetRows.spacing = 8
            self.presetRows.translatesAutoresizingMaskIntoConstraints = false
            scroll.addSubview(self.presetRows)
            NSLayoutConstraint.activate([
                self.presetRows.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
                self.presetRows.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
                self.presetRows.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
                self.presetRows.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
                self.presetRows.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor)
            ])
            self.content.addArrangedSubview(scroll)
            self.controls.addArrangedSubview(self.button("Сохранить текущие", icon: "plus") { [weak self] in self?.createPreset() })
            self.refreshPresets()
        } else {
            self.search.placeholder = "Поиск по названию или номеру"
            self.search.searchBarStyle = .minimal
            self.search.delegate = self
            self.content.addArrangedSubview(self.search)
            self.grid.backgroundColor = .clear
            self.grid.keyboardDismissMode = .onDrag
            self.grid.register(SidegramGiftCell.self, forCellWithReuseIdentifier: "regularGift")
            self.grid.register(SidegramGiftCell.self, forCellWithReuseIdentifier: "collectibleGift")
            self.grid.dataSource = self
            self.grid.delegate = self
            self.content.addArrangedSubview(self.grid)
            self.controls.distribution = .fillEqually
            for (title, icon, action) in [
                ("Показать", "eye", #selector(self.showGifts)),
                ("Скрыть", "eye.slash", #selector(self.hideGifts)),
                ("Продать", "tag", #selector(self.sellGifts)),
                ("Передать", "arrow.right.circle", #selector(self.transferGifts))
            ] {
                let button = self.button(title, icon: icon, action: nil)
                button.addTarget(self, action: action, for: .touchUpInside)
                self.controls.addArrangedSubview(button)
            }
        }
        self.controls.spacing = 4
        self.controls.heightAnchor.constraint(equalToConstant: self.presetsOnly ? 52 : 62).isActive = true
        self.content.addArrangedSubview(self.status)
        self.content.addArrangedSubview(self.controls)
        self.updateControls()
        self.stateDisposable = (self.gifts.state |> deliverOnMainQueue).start(next: { [weak self] state in
            guard let self else { return }
            self.state = state
            self.refreshGrid()
            if self.presetsOnly || self.selectAllPending || !(self.search.text ?? "").isEmpty {
                if case .ready(canLoadMore: true, nextOffset: _) = state.dataState {
                    self.gifts.loadMore()
                } else if case .ready(canLoadMore: false, nextOffset: _) = state.dataState, self.selectAllPending {
                    self.selectAllPending = false
                    self.selected.formUnion(self.visible.compactMap(\.reference))
                    self.refreshSelection()
                }
            }
            self.updateControls()
        })
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        let insets = layout.insets(options: [.input])
        let top = self.navigationLayout(layout: layout).navigationFrame.maxY + 8
        self.content.frame = CGRect(x: 12 + layout.safeInsets.left, y: top, width: max(1, layout.size.width - 24 - layout.safeInsets.left - layout.safeInsets.right), height: max(1, layout.size.height - top - insets.bottom - 8))
        self.grid.collectionViewLayout.invalidateLayout()
    }

    private func button(_ title: String, icon: String, action: (() -> Void)?) -> UIButton {
        let button = UIButton(type: .system)
        var configuration = UIButton.Configuration.tinted()
        configuration.title = title
        configuration.image = UIImage(systemName: icon)
        configuration.imagePlacement = self.presetsOnly ? .leading : .top
        configuration.imagePadding = 3
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 3, leading: 1, bottom: 3, trailing: 1)
        configuration.baseForegroundColor = self.presentationData.theme.list.itemAccentColor
        if !self.presetsOnly {
            configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 18, weight: .medium)
            configuration.attributedTitle = AttributedString(title, attributes: AttributeContainer.font(.systemFont(ofSize: 12, weight: .medium)))
            configuration.titleAlignment = .center
            configuration.titleLineBreakMode = .byWordWrapping
            configuration.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4)
            button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            button.clipsToBounds = true
        }
        button.configuration = configuration
        if !self.presetsOnly {
            button.titleLabel?.numberOfLines = 2
            button.titleLabel?.textAlignment = .center
        }
        if let action {
            button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        }
        return button
    }

    private var allLoaded: Bool {
        if case .ready(canLoadMore: false, nextOffset: _)? = self.state?.dataState { return true }
        return false
    }

    private func updateControls() {
        let count = self.selected.count
        let enabled = !self.isWorking && !self.selectAllPending
        self.navigationItem.leftBarButtonItem?.isEnabled = !self.isWorking
        self.navigationItem.rightBarButtonItem?.isEnabled = enabled && self.state != nil
        self.grid.isUserInteractionEnabled = enabled
        self.presetRows.isUserInteractionEnabled = enabled && self.allLoaded
        for button in self.controls.arrangedSubviews.compactMap({ $0 as? UIButton }) {
            button.isEnabled = enabled && (self.presetsOnly ? self.allLoaded : count > 0)
        }
        if self.isWorking {
            self.status.text = "Применяем изменения…"
        } else if self.selectAllPending || (self.presetsOnly && !self.allLoaded) || self.state == nil {
            self.status.text = "Загружаем подарки…"
        } else {
            self.status.text = self.presetsOnly ? nil : "Выбрано: \(count)"
        }
        self.status.isHidden = self.status.text == nil
    }

    private func refreshGrid() {
        guard !self.presetsOnly else { return }
        let query = self.search.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.visible = (self.state?.gifts ?? []).filter { gift in
            guard gift.reference != nil, !gift.isRefunded else { return false }
            guard !query.isEmpty else { return true }
            switch gift.gift {
            case let .generic(item):
                return (item.title ?? "Подарок").localizedCaseInsensitiveContains(query)
            case let .unique(item):
                return "\(item.title) #\(item.number)".localizedCaseInsensitiveContains(query)
            }
        }
        self.grid.reloadData()
    }

    @objc private func selectAllGifts() {
        let visibleReferences = Set(self.visible.compactMap(\.reference))
        if self.allLoaded {
            if !visibleReferences.isEmpty && visibleReferences.isSubset(of: self.selected) {
                self.selected.subtract(visibleReferences)
            } else {
                self.selected.formUnion(visibleReferences)
            }
            self.refreshSelection()
        } else {
            self.selectAllPending = true
            self.gifts.loadMore()
        }
        self.updateControls()
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { self.visible.count }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let width = floor(max(3, collectionView.bounds.width - 20) / 3)
        return CGSize(width: width, height: width)
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let gift = self.visible[indexPath.item]
        let reuseIdentifier: String
        switch gift.gift {
        case .generic:
            reuseIdentifier = "regularGift"
        case .unique:
            reuseIdentifier = "collectibleGift"
        }
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: reuseIdentifier, for: indexPath) as! SidegramGiftCell
        self.configure(cell, with: gift, at: indexPath)
        return cell
    }

    private func refreshSelection() {
        for case let cell as SidegramGiftCell in self.grid.visibleCells {
            guard let indexPath = self.grid.indexPath(for: cell),
                  self.visible.indices.contains(indexPath.item),
                  self.visible[indexPath.item].reference == cell.giftReference else { continue }
            self.configure(cell, with: self.visible[indexPath.item], at: indexPath)
        }
    }

    private func configure(_ cell: SidegramGiftCell, with gift: Gift, at indexPath: IndexPath) {
        cell.giftReference = gift.reference
        let subject: GiftItemComponent.Subject
        let ribbon: GiftItemComponent.Ribbon?
        switch gift.gift {
        case let .generic(item):
            subject = .starGift(gift: item, price: "")
            ribbon = nil
        case let .unique(item):
            subject = .uniqueGift(gift: item, price: nil)
            ribbon = GiftItemComponent.Ribbon(text: "#\(item.number)", font: .monospaced, color: .blue, outline: nil)
        }
        let size = self.collectionView(self.grid, layout: self.grid.collectionViewLayout, sizeForItemAt: indexPath)
        let _ = cell.component.update(transition: .immediate, component: AnyComponent(GiftItemComponent(
            context: self.context, style: .glass, theme: self.presentationData.theme, strings: self.presentationData.strings,
            subject: subject, ribbon: ribbon, isHidden: !gift.savedToProfile,
            isSelected: gift.reference.map(self.selected.contains) ?? false, mode: .select, allowAnimations: false,
            action: { [weak self, weak cell] in
                guard let self, let cell, !self.isWorking, !self.selectAllPending,
                      let reference = cell.giftReference,
                      let indexPath = self.grid.indexPath(for: cell),
                      self.visible.indices.contains(indexPath.item) else { return }
                let currentGift = self.visible[indexPath.item]
                guard currentGift.reference == reference else { return }
                if !self.selected.insert(reference).inserted {
                    self.selected.remove(reference)
                }
                self.configure(cell, with: currentGift, at: indexPath)
                self.updateControls()
            }
        )), environment: {}, containerSize: size)
        if let view = cell.component.view {
            if view.superview == nil { cell.contentView.addSubview(view) }
            view.frame = CGRect(origin: .zero, size: size)
        }
    }

    func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        if indexPath.item >= self.visible.count - 6, !self.allLoaded { self.gifts.loadMore() }
    }

    private var selectedGifts: [Gift] {
        (self.state?.gifts ?? []).filter { gift in gift.reference.map(self.selected.contains) ?? false }
    }

    @objc private func showGifts() { self.changeVisibility(true) }
    @objc private func hideGifts() { self.changeVisibility(false) }

    private func changeVisibility(_ visible: Bool) {
        let changes = self.selectedGifts.compactMap { gift -> (StarGiftReference, Bool)? in
            gift.savedToProfile == visible ? nil : gift.reference.map { ($0, visible) }
        }
        self.applyVisibility(changes)
    }

    private func applyVisibility(_ changes: [(StarGiftReference, Bool)]) {
        self.run(changes.map { reference, visible in
            self.context.engine.payments.setStarGiftVisibility(reference: reference, added: visible)
        })
    }

    private func eligibleGifts(forTransfer: Bool) -> [(StarGiftReference, Int64)]? {
        let now = Int64(Date().timeIntervalSince1970)
        let gifts = self.selectedGifts
        let eligible = gifts.compactMap { gift -> (StarGiftReference, Int64)? in
            guard !gift.isRefunded, let reference = gift.reference,
                  case let .unique(item) = gift.gift, item.hostPeerId == nil else { return nil }
            let availableAt = forTransfer ? gift.canTransferDate : gift.canResaleDate
            guard Int64(availableAt ?? 0) <= now else { return nil }
            return (reference, forTransfer ? max(0, gift.transferStars ?? 0) : 0)
        }
        guard !eligible.isEmpty, eligible.count == gifts.count else {
            self.alert("Действие недоступно", "Для продажи или передачи выберите коллекционные подарки без действующих ограничений.")
            return nil
        }
        return eligible
    }

    @objc private func sellGifts() {
        guard let gifts = self.eligibleGifts(forTransfer: false) else { return }
        self.input(title: "Цена в звёздах", message: "Цена за каждый из \(gifts.count) подарков", keyboard: .numberPad) { [weak self] text in
            guard let self else { return }
            guard let value = Int64(text), value > 0 else {
                self.alert("Проверьте цену", "Введите целое положительное число.")
                return
            }
            self.confirm("Выставить на продажу?", "\(gifts.count) подарков по \(value) ⭐ за каждый") { [weak self] in
                SidegramFaceID.gift.authorize {
                    guard let self else { return }
                    let price = CurrencyAmount(amount: StarsAmount(value: value, nanos: 0), currency: .stars)
                    self.run(gifts.map { reference, _ in
                        self.operationResult(self.gifts.updateStarGiftResellPrice(reference: reference, price: price))
                    })
                }
            }
        }
    }

    @objc private func transferGifts() {
        guard let gifts = self.eligibleGifts(forTransfer: true) else { return }
        let picker = self.context.sharedContext.makePeerSelectionController(PeerSelectionControllerParams(context: self.context, filter: [.onlyPrivateChats, .excludeSecretChats, .excludeSavedMessages, .excludeBots, .doNotSearchMessages], hasContactSelector: false, title: "Кому передать подарки"))
        picker.peerSelected = { [weak self, weak picker] peer, _ in
            guard let self, case .user = peer, peer.id != self.context.account.peerId else { return }
            picker?.dismiss()
            Queue.mainQueue().after(0.35, { [weak self] in
                guard let self else { return }
                let name = peer.displayTitle(strings: self.presentationData.strings, displayOrder: self.presentationData.nameDisplayOrder)
                let fee = gifts.reduce(Decimal.zero) { $0 + Decimal($1.1) }
                self.confirm("Передать подарки?", "Получатель: \(name)\nПодарков: \(gifts.count)\nКомиссия: \(fee) ⭐") { [weak self] in
                    SidegramFaceID.gift.authorize {
                        guard let self else { return }
                        self.run(gifts.map { reference, cost in
                            self.operationResult(self.context.engine.payments.transferStarGift(prepaid: cost == 0, reference: reference, peerId: peer.id, confirmedFee: cost))
                        })
                    }
                }
            })
        }
        self.push(picker)
    }

    private func operationResult<E>(_ signal: Signal<Never, E>) -> Signal<Bool, NoError> {
        return Signal { subscriber in
            return signal.start(error: { _ in
                subscriber.putNext(false)
                subscriber.putCompletion()
            }, completed: {
                subscriber.putNext(true)
                subscriber.putCompletion()
            })
        }
    }

    private func run(_ operations: [Signal<Bool, NoError>]) {
        guard !self.isWorking else { return }
        guard !operations.isEmpty else {
            self.alert("Готово", "Видимость подарков уже соответствует выбору.")
            return
        }
        self.isWorking = true
        self.updateControls()
        func next(_ index: Int, _ completed: Int) {
            if index == operations.count {
                self.isWorking = false
                self.selected.removeAll()
                self.state = nil
                self.gifts.reload()
                self.giftsChanged()
                self.context.starsContext?.load(force: true)
                self.refreshGrid()
                self.updateControls()
                self.alert("Готово", "Выполнено: \(completed) из \(operations.count).")
                return
            }
            let _ = (operations[index] |> take(1) |> deliverOnMainQueue).startStandalone(next: { success in
                next(index + 1, completed + (success ? 1 : 0))
            })
        }
        next(0, 0)
    }

    private func refreshPresets() {
        let presets = self.presets
        self.renderPresets(presets)
        self.emojiDisposable?.dispose()
        guard !presets.isEmpty else { return }
        self.emojiDisposable = (self.context.engine.stickers.resolveInlineStickers(fileIds: Array(Set(presets.map(\.emojiId))))
        |> deliverOnMainQueue).start(next: { [weak self] files in
            guard let self else { return }
            self.emojiFiles = files
            self.renderPresets(presets)
        })
    }

    private func renderPresets(_ presets: [SidegramGiftPreset]) {
        for row in self.presetRows.arrangedSubviews { row.removeFromSuperview() }
        if presets.isEmpty {
            let emptyLabel = UILabel()
            emptyLabel.text = "Сохранённых пресетов пока нет"
            emptyLabel.textAlignment = .center
            emptyLabel.textColor = self.presentationData.theme.list.itemSecondaryTextColor
            emptyLabel.font = .preferredFont(forTextStyle: .footnote)
            self.presetRows.addArrangedSubview(emptyLabel)
        }
        for preset in presets {
            let row = UIStackView()
            row.alignment = .center
            row.spacing = 12
            row.backgroundColor = self.presentationData.theme.list.itemBlocksBackgroundColor
            row.layer.cornerRadius = 12
            row.isLayoutMarginsRelativeArrangement = true
            row.layoutMargins = UIEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
            let icon = UIView()
            let size = CGSize(width: 28, height: 28)
            icon.widthAnchor.constraint(equalToConstant: size.width).isActive = true
            icon.heightAnchor.constraint(equalToConstant: size.height).isActive = true
            if let file = self.emojiFiles[preset.emojiId] {
                let emoji = ChatTextInputTextCustomEmojiAttribute(interactivelySelectedFromPackId: nil, fileId: preset.emojiId, file: file)
                let layer = InlineStickerItemLayer(context: .account(self.context), userLocation: .other, attemptSynchronousLoad: false, emoji: emoji, file: file, cache: self.context.animationCache, renderer: self.context.animationRenderer, placeholderColor: self.presentationData.theme.list.mediaPlaceholderColor, pointSize: size)
                layer.frame = CGRect(origin: .zero, size: size)
                layer.isVisibleForAnimations = true
                icon.layer.addSublayer(layer)
            }
            row.addArrangedSubview(icon)
            let button = UIButton(type: .system)
            button.setTitle(preset.name, for: .normal)
            button.contentHorizontalAlignment = .leading
            button.addAction(UIAction { [weak self] _ in
                self?.confirm("Загрузить пресет?", "В профиле будут показаны подарки из «\(preset.name)». Остальные будут скрыты.") { [weak self] in
                    guard let self, self.allLoaded else { return }
                    let changes = (self.state?.gifts ?? []).compactMap { gift -> (StarGiftReference, Bool)? in
                        guard let reference = gift.reference, !gift.isRefunded else { return nil }
                        let visible = preset.visibleGifts.contains(reference)
                        return gift.savedToProfile == visible ? nil : (reference, visible)
                    }
                    self.applyVisibility(changes)
                }
            }, for: .touchUpInside)
            row.addArrangedSubview(button)
            self.presetRows.addArrangedSubview(row)
        }
    }

    private func createPreset() {
        guard self.allLoaded else { return }
        let visible = Set((self.state?.gifts ?? []).filter { $0.savedToProfile && !$0.isRefunded }.compactMap(\.reference))
        self.input(title: "Новый пресет", message: "Введите название и выберите премиум-эмодзи.", keyboard: .default) { [weak self] name in
            guard let self, !name.isEmpty else { return }
            let context = self.context
            let picker = EmojiStatusSelectionController(context: context, mode: .backgroundSelection(completion: { [weak self] file in
                guard let self, let file else { return }
                let preset = SidegramGiftPreset(name: name, emojiId: file.fileId.id, visibleGifts: visible)
                if let data = try? JSONEncoder().encode(self.presets + [preset]) {
                    UserDefaults.standard.set(data, forKey: self.presetKey)
                    self.refreshPresets()
                }
            }), sourceView: self.controls, emojiContent: EmojiPagerContentComponent.emojiInputData(
                context: context, animationCache: context.animationCache, animationRenderer: context.animationRenderer,
                isStandalone: false, subject: .status, hasTrending: false, topReactionItems: [],
                areUnicodeEmojiEnabled: false, areCustomEmojiEnabled: true, chatPeerId: context.account.peerId,
                selectedItems: [], topStatusTitle: nil
            ), currentSelection: nil, destinationItemView: { nil })
            self.present(picker, in: .window(.root))
        }
    }

    private func input(title: String, message: String, keyboard: UIKeyboardType, action: @escaping (String) -> Void) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addTextField { field in field.keyboardType = keyboard }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Далее", style: .default) { [weak alert] _ in
            let text = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            Queue.mainQueue().after(0.35, { action(text) })
        })
        self.present(alert, animated: true)
    }

    private func confirm(_ title: String, _ message: String, action: @escaping () -> Void) {
        self.present(textAlertController(context: self.context, title: title, text: message, actions: [
            TextAlertAction(type: .genericAction, title: "Отмена", action: {}),
            TextAlertAction(type: .defaultAction, title: "Подтвердить", action: action)
        ]), in: .window(.root))
    }

    private func alert(_ title: String, _ message: String) {
        self.present(textAlertController(context: self.context, title: title, text: message, actions: [
            TextAlertAction(type: .defaultAction, title: "OK", action: {})
        ]), in: .window(.root))
    }
}

extension SidegramGiftManager: UISearchBarDelegate {
    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        self.refreshGrid()
        if !searchText.isEmpty && !self.allLoaded { self.gifts.loadMore() }
    }
}
