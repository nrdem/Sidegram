import Foundation
import UIKit
import PhotosUI
import Display
import AccountContext
import TelegramCore
import TelegramPresentationData
import EmojiTextAttachmentView
import TextFormat

public struct LocalGiftAppearance: Codable {
    public let imageData: Data?
    public let sticker: TelegramMediaFile?
    public let stars: Int64?

    static let changed = Notification.Name("LocalGiftAppearanceChanged")

    private static func fileURL(_ id: Int64) throws -> URL {
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return root.appendingPathComponent("LocalGiftAppearance", isDirectory: true).appendingPathComponent("\(id).plist")
    }

    static func load(_ id: Int64) -> LocalGiftAppearance? {
        guard let url = try? fileURL(id), let data = try? Data(contentsOf: url) else {
            return nil
        }
        return try? PropertyListDecoder().decode(LocalGiftAppearance.self, from: data)
    }

    static func save(_ value: LocalGiftAppearance?, id: Int64) throws {
        let url = try fileURL(id)
        if let value {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            try encoder.encode(value).write(to: url, options: .atomic)
        } else if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        NotificationCenter.default.post(name: changed, object: nil, userInfo: ["id": id])
    }
}

func sidegramArchivedGiftPreview(_ gift: StarGift.Gift) -> UIImage? {
    guard gift.file.fileId.namespace == Namespaces.Media.LocalFile, gift.file.fileId.id == -gift.id else {
        return nil
    }
    return UIImage(bundleImageName: "SidegramArchivedGift\(gift.id)")
}

public final class LocalGiftImageView: UIImageView {
    public private(set) var appearance: LocalGiftAppearance?
    public var appearanceUpdated: (() -> Void)?
    private var giftId: Int64?
    private var fallbackImage: UIImage?
    private weak var context: AccountContext?
    private var stickerLayer: InlineStickerItemLayer?

    public var hasReplacement: Bool {
        return self.image != nil || self.stickerLayer != nil
    }

    public var allowsAnimation = true {
        didSet { self.updatePlayback() }
    }

    public override var isHidden: Bool {
        didSet { self.updatePlayback() }
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        self.contentMode = .scaleAspectFit
        self.isUserInteractionEnabled = false
        self.isAccessibilityElement = false
        NotificationCenter.default.addObserver(self, selector: #selector(self.appearanceChanged(_:)), name: LocalGiftAppearance.changed, object: nil)
    }

    required public init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    public func setGiftId(_ id: Int64?, context: AccountContext, fallbackImage: UIImage? = nil) {
        guard self.giftId != id || self.context !== context || self.fallbackImage != fallbackImage else {
            return
        }
        self.giftId = id
        self.fallbackImage = fallbackImage
        self.context = context
        self.reloadAppearance()
    }

    override public func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.stickerLayer?.frame = self.bounds
        CATransaction.commit()
    }

    override public func didMoveToWindow() {
        super.didMoveToWindow()
        self.updatePlayback()
    }

    private func updatePlayback() {
        self.stickerLayer?.isVisibleForAnimations =
            self.window != nil && !self.isHidden && self.allowsAnimation && !UIAccessibility.isReduceMotionEnabled
    }

    fileprivate func setContent(imageData: Data?, sticker: TelegramMediaFile?, context: AccountContext?) {
        self.image = imageData.flatMap { UIImage(data: $0) }
        self.stickerLayer?.removeFromSuperlayer()
        self.stickerLayer = nil
        if let sticker, let context {
            let item = InlineStickerItemLayer(
                context: .account(context),
                userLocation: .other,
                attemptSynchronousLoad: true,
                emoji: ChatTextInputTextCustomEmojiAttribute(
                    interactivelySelectedFromPackId: nil,
                    fileId: sticker.fileId.id,
                    file: sticker
                ),
                file: sticker,
                cache: context.animationCache,
                renderer: context.animationRenderer,
                placeholderColor: .clear,
                pointSize: CGSize(width: 144, height: 144)
            )
            self.stickerLayer = item
            self.layer.addSublayer(item)
            self.setNeedsLayout()
            self.updatePlayback()
        }
    }

    @objc private func appearanceChanged(_ notification: Notification) {
        guard let id = notification.userInfo?["id"] as? Int64, id == self.giftId else {
            return
        }
        self.reloadAppearance()
        self.appearanceUpdated?()
    }

    private func reloadAppearance() {
        self.appearance = self.giftId.flatMap { LocalGiftAppearance.load($0) }
        self.setContent(imageData: self.appearance?.imageData, sticker: self.appearance?.sticker, context: self.context)
        if !self.hasReplacement {
            self.image = self.fallbackImage
        }
    }
}

@available(iOS 15.0, *)
public final class LocalGiftEditorController: ViewController, PHPickerViewControllerDelegate {
    private let gift: StarGift.Gift
    private let context: AccountContext
    private let theme: PresentationTheme
    private let russian: Bool
    private let presentEmoji: (ViewController, TelegramMediaFile?, @escaping (TelegramMediaFile) -> Void) -> Void
    private var imageData: Data?
    private var sticker: TelegramMediaFile?
    private let preview = LocalGiftImageView(frame: .zero)
    private let artworkOnly: Bool
    private let priceField = UITextField()
    private let priceBadge = UILabel()
    private var scrollTopConstraint: NSLayoutConstraint?

    public init(
        gift: StarGift.Gift,
        context: AccountContext,
        theme: PresentationTheme,
        languageCode: String,
        artworkOnly: Bool = false,
        presentEmoji: @escaping (ViewController, TelegramMediaFile?, @escaping (TelegramMediaFile) -> Void) -> Void
    ) {
        self.gift = gift
        self.artworkOnly = artworkOnly
        self.context = context
        self.theme = theme
        self.russian = languageCode.hasPrefix("ru")
        self.presentEmoji = presentEmoji
        let appearance = LocalGiftAppearance.load(gift.id)
        self.imageData = appearance?.imageData
        self.sticker = appearance?.sticker
        super.init(navigationBarPresentationData: NavigationBarPresentationData(presentationData: context.sharedContext.currentPresentationData.with { $0 }))
        self.priceField.text = appearance?.stars.map { String($0) }
    }

    required public init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func localized(_ english: String, _ russian: String) -> String {
        return self.russian ? russian : english
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        self.overrideUserInterfaceStyle = self.theme.overallDarkAppearance ? .dark : .light
        self.title = self.localized("Gift appearance", "Оформление подарка")
        self.view.backgroundColor = self.theme.list.blocksBackgroundColor
        self.view.tintColor = self.theme.list.itemAccentColor
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: self.localized("Cancel", "Отмена"), style: .plain, target: self, action: #selector(self.close)
        )
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: self.localized("Save", "Сохранить"), style: .done, target: self, action: #selector(self.save)
        )

        let giftCard = UIView()
        giftCard.backgroundColor = self.theme.list.itemBlocksBackgroundColor
        giftCard.layer.cornerRadius = 22
        giftCard.layer.cornerCurve = .continuous
        giftCard.addSubview(self.preview)
        giftCard.addSubview(self.priceBadge)
        self.preview.translatesAutoresizingMaskIntoConstraints = false
        self.priceBadge.translatesAutoresizingMaskIntoConstraints = false
        self.priceBadge.textAlignment = .center
        self.priceBadge.font = .preferredFont(forTextStyle: .headline)
        self.priceBadge.adjustsFontForContentSizeCategory = true
        self.priceBadge.textColor = self.view.tintColor
        self.priceBadge.backgroundColor = self.view.tintColor.withAlphaComponent(0.13)
        self.priceBadge.layer.cornerRadius = 16
        self.priceBadge.clipsToBounds = true
        self.priceBadge.isHidden = self.artworkOnly
        NSLayoutConstraint.activate([
            self.preview.topAnchor.constraint(equalTo: giftCard.topAnchor, constant: 18),
            self.preview.centerXAnchor.constraint(equalTo: giftCard.centerXAnchor),
            self.preview.widthAnchor.constraint(equalToConstant: 140),
            self.preview.heightAnchor.constraint(equalTo: self.preview.widthAnchor),
            self.priceBadge.topAnchor.constraint(equalTo: self.preview.bottomAnchor, constant: 6),
            self.priceBadge.centerXAnchor.constraint(equalTo: giftCard.centerXAnchor),
            self.priceBadge.widthAnchor.constraint(greaterThanOrEqualToConstant: 94),
            self.priceBadge.leadingAnchor.constraint(greaterThanOrEqualTo: giftCard.leadingAnchor, constant: 12),
            self.priceBadge.trailingAnchor.constraint(lessThanOrEqualTo: giftCard.trailingAnchor, constant: -12),
            self.priceBadge.heightAnchor.constraint(greaterThanOrEqualToConstant: 32),
            self.priceBadge.bottomAnchor.constraint(equalTo: giftCard.bottomAnchor, constant: -16)
        ])

        let sources = UIStackView(arrangedSubviews: [
            self.button(self.localized("Photo", "Фото"), icon: "photo", action: #selector(self.pickPhoto)),
            self.button(self.localized("Premium Emoji", "Премиум-эмодзи"), icon: "face.smiling", action: #selector(self.pickEmoji))
        ])
        sources.distribution = .fillEqually
        sources.spacing = 10

        let priceTitle = UILabel()
        priceTitle.text = self.localized("Display price", "Цена на карточке")
        priceTitle.font = .preferredFont(forTextStyle: .subheadline)
        priceTitle.adjustsFontForContentSizeCategory = true
        priceTitle.textColor = self.theme.list.itemPrimaryTextColor
        self.priceField.keyboardType = .numberPad
        self.priceField.borderStyle = .roundedRect
        self.priceField.placeholder = self.gift.price.formatted()
        self.priceField.accessibilityLabel = priceTitle.text
        self.priceField.addTarget(self, action: #selector(self.updatePriceBadge), for: .editingChanged)
        self.priceField.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true

        let info = UILabel()
        info.numberOfLines = 0
        info.font = .preferredFont(forTextStyle: .footnote)
        info.adjustsFontForContentSizeCategory = true
        info.textColor = self.theme.list.itemSecondaryTextColor
        info.text = self.localized(
            "Visible on this device. Telegram charges the original price of \(self.gift.price) Stars.",
            "Видно на этом устройстве. Telegram списывает исходную цену: \(self.gift.price) ⭐."
        )

        let price = UIStackView(arrangedSubviews: [priceTitle, self.priceField, info])
        price.axis = .vertical
        price.spacing = 8

        let original = self.button(
            self.localized("Use original artwork", "Вернуть исходную картинку"), icon: "arrow.uturn.backward",
            action: #selector(self.clearArtwork)
        )
        let reset = self.button(
            self.localized("Reset appearance", "Сбросить оформление"), icon: "trash",
            action: #selector(self.reset)
        )
        reset.tintColor = self.theme.actionSheet.destructiveActionTextColor
        let stack = UIStackView(arrangedSubviews: self.artworkOnly ? [giftCard, sources, original, reset] : [giftCard, sources, original, price, reset])
        stack.axis = .vertical
        stack.spacing = 12
        stack.setCustomSpacing(20, after: original)

        let scroll = UIScrollView()
        scroll.keyboardDismissMode = .interactive
        self.view.addSubview(scroll)
        scroll.addSubview(stack)
        scroll.translatesAutoresizingMaskIntoConstraints = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        let safeArea = self.view.safeAreaLayoutGuide
        let scrollTopConstraint = scroll.topAnchor.constraint(equalTo: self.view.topAnchor)
        self.scrollTopConstraint = scrollTopConstraint
        NSLayoutConstraint.activate([
            scrollTopConstraint,
            scroll.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -20),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -16),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32)
        ])
        self.updatePreview()
        self.updatePriceBadge()
    }

    private func button(_ title: String, icon: String, action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        var configuration = UIButton.Configuration.tinted()
        configuration.title = title
        configuration.image = UIImage(systemName: icon)
        configuration.imagePadding = 7
        configuration.cornerStyle = .large
        button.configuration = configuration
        button.addTarget(self, action: action, for: .touchUpInside)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return button
    }

    private func updatePreview() {
        let fallback = sidegramArchivedGiftPreview(self.gift)
        let file = self.imageData == nil ? (self.sticker ?? (fallback == nil ? self.gift.file : nil)) : nil
        self.preview.setContent(imageData: self.imageData, sticker: file, context: self.context)
        if !self.preview.hasReplacement {
            self.preview.image = fallback
        }
    }

    @objc private func updatePriceBadge() {
        let number = self.priceField.text.flatMap { Int64($0) } ?? self.gift.price
        self.priceBadge.text = "  ★ \(number.formatted())  "
    }

    @objc private func pickEmoji() {
        self.view.endEditing(true)
        self.presentEmoji(self, self.sticker) { [weak self] file in
            guard let self else { return }
            self.imageData = nil
            self.sticker = file
            self.updatePreview()
        }
    }

    public override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        self.scrollTopConstraint?.constant = self.cleanNavigationHeight
    }

    @objc private func close() {
        self.dismiss()
    }

    @objc private func pickPhoto() {
        self.view.endEditing(true)
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.selectionLimit = 1
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        self.present(picker, animated: true)
    }

    public func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true) { [weak self] in
            guard let self, let provider = results.first?.itemProvider else {
                return
            }
            self.navigationItem.rightBarButtonItem?.isEnabled = false
            provider.loadObject(ofClass: UIImage.self) { [weak self] object, _ in
                DispatchQueue.main.async {
                    guard let self else {
                        return
                    }
                    self.navigationItem.rightBarButtonItem?.isEnabled = true
                    guard let image = object as? UIImage, max(image.size.width, image.size.height) > 0 else {
                        self.showError(self.localized("Could not open this photo.", "Не удалось открыть фото."))
                        return
                    }
                    let scale = min(1.0, 512.0 / max(image.size.width, image.size.height))
                    let size = CGSize(width: max(1.0, image.size.width * scale), height: max(1.0, image.size.height * scale))
                    let format = UIGraphicsImageRendererFormat()
                    format.scale = 1
                    let data = UIGraphicsImageRenderer(size: size, format: format).pngData { _ in
                        image.draw(in: CGRect(origin: .zero, size: size))
                    }
                    self.imageData = data
                    self.sticker = nil
                    self.updatePreview()
                }
            }
        }
    }

    @objc private func clearArtwork() {
        self.imageData = nil
        self.sticker = nil
        self.updatePreview()
    }

    @objc private func save() {
        let input = self.priceField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let stars = Int64(input)
        if !input.isEmpty {
            guard let stars, stars >= 0 else {
                self.showError(self.localized("Enter a whole number of Stars or leave the field empty.", "Введите целое число звёзд или оставьте поле пустым."))
                return
            }
        }
        let appearance = LocalGiftAppearance(imageData: self.imageData, sticker: self.sticker, stars: stars)
        self.persist(self.imageData == nil && self.sticker == nil && stars == nil ? nil : appearance)
    }

    @objc private func reset() {
        self.persist(nil)
    }

    private func persist(_ value: LocalGiftAppearance?) {
        do {
            try LocalGiftAppearance.save(value, id: self.gift.id)
            self.close()
        } catch {
            self.showError(self.localized("Could not save changes.", "Не удалось сохранить изменения."))
        }
    }

    private func showError(_ message: String) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        self.present(alert, animated: true)
    }
}
