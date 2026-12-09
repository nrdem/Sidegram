import Foundation
import UIKit
import AsyncDisplayKit
import Display
import AccountContext
import SwiftSignalKit
import TelegramPresentationData
import PresentationDataUtils
import ItemListUI
import AvatarNode
import AppBundle
import TelegramCore
import TelegramStringFormatting
import TextFormat
import SettingsUI
import GiftOptionsScreen

func sidegramSettingsIcon(_ name: String, theme: PresentationTheme) -> UIImage? {
    return generateTintedImage(
        image: UIImage(bundleImageName: "Settings/Sidegram\(name)"),
        color: theme.overallDarkAppearance ? .white : .black
    )
}

private func drawSidegramPreviewArtwork(_ image: UIImage, in bounds: CGRect, width: CGFloat, height: CGFloat, context: CGContext) {
    guard image.size.height > 0 else { return }
    let viewport = CGRect(x: bounds.maxX - min(width, bounds.width), y: bounds.minY, width: min(width, bounds.width), height: bounds.height)
    let artworkWidth = height * image.size.width / image.size.height
    let artwork = CGRect(x: viewport.maxX - artworkWidth, y: viewport.midY - height / 2, width: artworkWidth, height: height)
    guard let fade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor.white.withAlphaComponent(0).cgColor, UIColor.white.cgColor] as CFArray, locations: [0, 0.46]) else { return }
    context.saveGState()
    context.clip(to: viewport)
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    image.draw(in: artwork, blendMode: .normal, alpha: 0.89)
    context.setBlendMode(.destinationIn)
    context.drawLinearGradient(fade, start: CGPoint(x: viewport.minX, y: viewport.midY), end: CGPoint(x: viewport.maxX, y: viewport.midY), options: [.drawsAfterEndLocation])
    context.endTransparencyLayer()
    context.restoreGState()
}

enum SidegramMemberNameplate: String, CaseIterable {
    case catBeans = "CatBeans"
    case secretAgent = "SecretAgent"
    case yuleCat = "YuleCat"
    case bunnyRawr = "BunnyRawr"
    case moonBloomNoir = "MoonBloomNoir"
    case starStruckNoir = "StarStruckNoir"
    case wanderingEyes = "WanderingEyes"
    case ellenJoe = "EllenJoe"
    case berryBunny = "BerryBunny"
    case cosmicStorm = "CosmicStorm"
    case fireflyMeadow = "FireflyMeadow"
    case starfallTidesRose = "StarfallTidesRose"
    case starlightWhales = "StarlightWhales"
    case aurora = "Aurora"
    case pixieDust = "PixieDust"
    case cyclingLightsVaporwave = "CyclingLightsVaporwave"
    case twilight = "Twilight"
    case spiritOfSpring = "SpiritOfSpring"
    case cherryBlossoms = "CherryBlossoms"
    case koiPond = "KoiPond"
    case vengeance = "Vengeance"
    case angels = "Angels"
    case lilyOfTheValley = "LilyOfTheValley"
    case dreamHop = "DreamHop"
    case nevermore = "Nevermore"
    case darkRosesWhite = "DarkRosesWhite"
    case theSameDuck = "TheSameDuck"
    case fairies = "Fairies"
    case magicHeartsBlue = "MagicHeartsBlue"
    case midnightMantas = "MidnightMantas"
    case pitterPatter = "PitterPatter"
    case cloudNine = "CloudNine"
    case sharkFin = "SharkFin"
    case kuromiMyMelody = "KuromiMyMelody"
    case ichiNyan = "IchiNyan"
    case elysianTides = "ElysianTides"
    case fallingStars = "FallingStars"
    case sprayDoodles = "SprayDoodles"
    case cosmicGuardian = "CosmicGuardian"
    case sweetheartCharm = "SweetheartCharm"
    case cherrySurprise = "CherrySurprise"
    case bananaBliss = "BananaBliss"
    case toasty = "Toasty"
    case busyBee = "BusyBee"
    case glowies = "Glowies"
    case starStruck = "StarStruck"
    case heartsReflection = "HeartsReflection"
    case gudetama = "Gudetama"
    case pochacco = "Pochacco"
    case ladybugLuau = "LadybugLuau"
    case rolyPolyPink = "RolyPolyPink"
    case trappedSouls = "TrappedSouls"
    case alwaysWatching = "AlwaysWatching"

    var title: String {
        switch self {
        case .catBeans: return "Cat Beans"
        case .secretAgent: return "Secret Agent"
        case .yuleCat: return "Yule Cat"
        case .bunnyRawr: return "Bunny Rawr"
        case .moonBloomNoir: return "Moon Bloom Noir"
        case .starStruckNoir: return "Star Struck Noir"
        case .wanderingEyes: return "Wandering Eyes"
        case .ellenJoe: return "Ellen Joe"
        case .berryBunny: return "Berry Bunny"
        case .cosmicStorm: return "Cosmic Storm"
        case .fireflyMeadow: return "Firefly Meadow"
        case .starfallTidesRose: return "Starfall Tides (Rose)"
        case .starlightWhales: return "Starlight Whales"
        case .aurora: return "Aurora"
        case .pixieDust: return "Pixie Dust"
        case .cyclingLightsVaporwave: return "Cycling Lights (Vaporwave)"
        case .twilight: return "Twilight"
        case .spiritOfSpring: return "Spirit of Spring"
        case .cherryBlossoms: return "Cherry Blossoms"
        case .koiPond: return "Koi Pond"
        case .vengeance: return "Vengeance"
        case .angels: return "Angels"
        case .lilyOfTheValley: return "Lily of the Valley"
        case .dreamHop: return "Dream Hop"
        case .nevermore: return "Nevermore"
        case .darkRosesWhite: return "Dark Roses (White)"
        case .theSameDuck: return "The Same Duck"
        case .fairies: return "Fairies"
        case .magicHeartsBlue: return "Magic Hearts (Blue)"
        case .midnightMantas: return "Midnight Mantas"
        case .pitterPatter: return "Pitter Patter"
        case .cloudNine: return "Cloud Nine"
        case .sharkFin: return "Shark Fin"
        case .kuromiMyMelody: return "Kuromi × My Melody"
        case .ichiNyan: return "Ichi-Nyan"
        case .elysianTides: return "Elysian Tides"
        case .fallingStars: return "Falling Stars"
        case .sprayDoodles: return "Spray Doodles"
        case .cosmicGuardian: return "Cosmic Guardian"
        case .sweetheartCharm: return "Sweetheart Charm"
        case .cherrySurprise: return "Cherry Surprise"
        case .bananaBliss: return "Banana Bliss"
        case .toasty: return "Toasty"
        case .busyBee: return "Busy Bee"
        case .glowies: return "Glowies"
        case .starStruck: return "Star Struck"
        case .heartsReflection: return "Heart’s Reflection"
        case .gudetama: return "Gudetama"
        case .pochacco: return "Pochacco"
        case .ladybugLuau: return "Ladybug Luau"
        case .rolyPolyPink: return "Roly Poly (Pink)"
        case .trappedSouls: return "Trapped Souls"
        case .alwaysWatching: return "Always Watching"
        }
    }

    var image: UIImage? {
        return UIImage(bundleImageName: "Settings/SidegramNameplate\(self.rawValue)")
    }

    static func key(for context: AccountContext) -> String {
        return SidegramReplyBackground.memberNameplateKey(for: context)
    }

    static func selected(for context: AccountContext) -> Self? {
        return UserDefaults.standard.string(forKey: self.key(for: context)).flatMap(Self.init(rawValue:))
    }
}

private struct SidegramMenuEntry: ItemListNodeEntry {
    enum Content: Equatable {
        case brand
        case radio(String, Bool)
        case nameplateChoice(SidegramMemberNameplate, Bool)
        case replyPreview(SidegramMemberNameplate?, String)
        case avatarDecorations([SidegramAvatarDecoration], String?)
        case roleColor(String, UInt32)
        case note(String)
        case destructive(String)
        case sectionTitle(String)
        case ghostToggle(String, Bool, Bool)
        case row(String, String, String, Bool)
        case toggle(String, Bool)
        case giftAddressLabel(String)
        case avatarPreview(String?, String, UIImage?)
        case nameplatePreview(SidegramMemberNameplate?, String, UIImage?)
        case badge(SidegramBadgeStyle, Bool)
    }

    private static let nameplateOptionStart: Int32 = 1000
    private static let replyNameplateOptionStart: Int32 = 1100

    static func nameplateOptionId(_ index: Int, forReply: Bool = false) -> Int32 {
        return (forReply ? replyNameplateOptionStart : nameplateOptionStart) + Int32(index)
    }

    static func nameplateOption(_ id: Int32, forReply: Bool = false) -> SidegramMemberNameplate? {
        let index = Int(id - (forReply ? replyNameplateOptionStart : nameplateOptionStart))
        let options = SidegramMemberNameplate.allCases
        return options.indices.contains(index) ? options[index] : nil
    }

    let stableId: Int32
    let section: ItemListSectionId
    let theme: PresentationTheme
    let content: Content

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.stableId == rhs.stableId && lhs.section == rhs.section && lhs.theme === rhs.theme && lhs.content == rhs.content
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.section != rhs.section { return lhs.section < rhs.section }
        func sortKey(_ id: Int32) -> (Int32, Int32) {
            if (1200..<1300).contains(id) { return (20, id) }
            if nameplateOption(id, forReply: true) != nil { return (70, id) }
            if id == 81 { return (79, -1) }
            if id == 43 { return (44, 1) }
            return nameplateOption(id) == nil ? (id, 0) : (48, id)
        }
        return sortKey(lhs.stableId) < sortKey(rhs.stableId)
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let (context, activate, ownPeer) = arguments as! (AccountContext, (Int32) -> Void, EnginePeer?)
        switch content {
        case let .sectionTitle(title):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: title, sectionId: section)
        case let .ghostToggle(title, value, enabled):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, enabled: enabled, maximumNumberOfLines: 0, sectionId: section, style: .blocks, updated: { _ in activate(stableId) })
        case let .destructive(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, titleMaximumNumberOfLines: 0, kind: .destructive, alignment: .natural, sectionId: section, style: .blocks, action: { activate(stableId) })
        case let .note(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: section)
        case let .roleColor(title, rgb):
            return sidegramColorRow(presentationData: presentationData, section: section, title: title, rgb: rgb, action: { activate(stableId) })
        case let .avatarDecorations(decorations, selected):
            return sidegramAvatarDecorationGridRow(theme: theme, decorations: decorations, selected: selected, peer: ownPeer, context: context, apply: { id in
                if let index = SidegramAvatarDecoration.catalog.firstIndex(where: { $0.id == id }) {
                    activate(1200 + Int32(index))
                }
            })
        case let .radio(title, checked):
            return ItemListCheckboxItem(presentationData: presentationData, systemStyle: .glass, title: title, titleMaximumNumberOfLines: 0, style: .left, checked: checked, zeroSeparatorInsets: false, sectionId: section, action: { activate(stableId) })
        case let .nameplateChoice(style, checked):
            let size = CGSize(width: 88, height: 30)
            let preview = style.image.map { artwork in
                UIGraphicsImageRenderer(size: size).image { renderer in
                    let bounds = CGRect(origin: .zero, size: size)
                    let outline = UIBezierPath(roundedRect: bounds, cornerRadius: 6)
                    outline.addClip()
                    theme.list.itemPrimaryTextColor.withAlphaComponent(0.10).setFill()
                    outline.fill()
                    drawSidegramPreviewArtwork(artwork, in: bounds, width: bounds.width, height: bounds.height, context: renderer.cgContext)
                }
            }
            return ItemListCheckboxItem(presentationData: presentationData, systemStyle: .glass, title: style.title, titleMaximumNumberOfLines: 0, style: .left, checked: checked, zeroSeparatorInsets: false, sectionId: section, trailingImage: preview, action: { activate(stableId) })
        case let .replyPreview(style, name):
            let size = CGSize(width: 330, height: 128)
            let image = UIGraphicsImageRenderer(size: size).image { renderer in
                let incoming = CGRect(x: 0, y: 1, width: 265, height: 81)
                theme.list.itemBlocksBackgroundColor.setFill()
                UIBezierPath(roundedRect: incoming, cornerRadius: 13).fill()

                let quote = CGRect(x: 9, y: 8, width: 247, height: 46)
                let quotePath = UIBezierPath(roundedRect: quote, cornerRadius: 6)
                theme.list.itemPrimaryTextColor.withAlphaComponent(0.10).setFill()
                quotePath.fill()
                let graphics = renderer.cgContext
                graphics.saveGState()
                quotePath.addClip()
                if let artwork = style?.image {
                    drawSidegramPreviewArtwork(artwork, in: quote, width: 128, height: 38, context: graphics)
                }
                theme.list.itemAccentColor.setFill()
                UIRectFill(CGRect(x: quote.minX, y: quote.minY, width: 3, height: quote.height))
                graphics.restoreGState()

                func label(_ text: String, frame: CGRect, color: UIColor, bold: Bool = false) {
                    let font = UIFont.systemFont(ofSize: 13, weight: bold ? .semibold : .regular)
                    let paragraph = NSMutableParagraphStyle()
                    paragraph.lineBreakMode = .byTruncatingTail
                    let line = CGRect(x: frame.minX, y: frame.midY - font.lineHeight / 2, width: frame.width, height: ceil(font.lineHeight))
                    (text as NSString).draw(in: line, withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph])
                }

                let quoteTextWidth = style == nil ? quote.width - 18 : quote.width * 0.54
                label(name, frame: CGRect(x: quote.minX + 9, y: quote.minY + 4, width: quoteTextWidth, height: 18), color: theme.list.itemPrimaryTextColor, bold: true)
                label("Доброе утро! 👋", frame: CGRect(x: quote.minX + 9, y: quote.minY + 23, width: quoteTextWidth, height: 18), color: theme.list.itemPrimaryTextColor)
                label("Знаешь, который час?", frame: CGRect(x: 10, y: 57, width: 245, height: 20), color: theme.list.itemPrimaryTextColor)

                let outgoing = CGRect(x: 135, y: 89, width: 195, height: 34)
                theme.list.itemAccentColor.setFill()
                UIBezierPath(roundedRect: outgoing, cornerRadius: 13).fill()
                label("В Токио утро 😎", frame: outgoing.insetBy(dx: 12, dy: 0), color: theme.list.itemCheckColors.foregroundColor)
            }
            return ItemListTextItem(presentationData: presentationData, text: .plain("Предпросмотр"), sectionId: section, textAlignment: .center, headerImage: image, wideHeaderImage: true)
        case .brand:
            let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
            let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
            let value = build.isEmpty ? version : "\(version) (\(build))"
            let text = NSMutableAttributedString(string: "Sidegram", attributes: [.font: UIFont.systemFont(ofSize: 32, weight: .bold), .foregroundColor: theme.list.itemPrimaryTextColor])
            if !value.isEmpty {
                text.append(NSAttributedString(string: "\n" + value, attributes: [.font: UIFont.systemFont(ofSize: 15), .foregroundColor: theme.list.itemSecondaryTextColor]))
            }
            return ItemListTextItem(presentationData: presentationData, text: .custom(context: context, string: text), sectionId: section, textAlignment: .center, additionalInsets: UIEdgeInsets(top: 22, left: 0, bottom: 24, right: 0), headerImage: sidegramSettingsIcon("Menu", theme: theme))
        case let .row(title, detail, iconName, expanded):
            let color: UIColor = theme.overallDarkAppearance ? .white : .black
            let icon = iconName == "sidegram" ? sidegramSettingsIcon("Menu", theme: theme) : generateTintedImage(image: UIImage(systemName: iconName), color: color)
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, icon: icon, title: title, titleMaximumNumberOfLines: 0, label: detail, labelStyle: detail.isEmpty ? .text : .multilineDetailText, sectionId: section, style: .blocks, disclosureStyle: expanded ? .none : .arrow, action: { activate(stableId) })
        case let .toggle(title, enabled):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: enabled, enabled: true, maximumNumberOfLines: 0, sectionId: section, style: .blocks, updated: { _ in activate(stableId) })
        case let .giftAddressLabel(value):
            return ItemListSingleLineInputItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: NSAttributedString(string: "Окончание .ton", textColor: theme.list.itemPrimaryTextColor),
                text: value,
                placeholder: "Например, .side",
                type: .regular(capitalization: false, autocorrection: false),
                spacing: 16.0,
                sectionId: section,
                textUpdated: { text in
                    SidegramGiftAddressSettings.setLabel(text, accountPeerId: context.account.peerId.toInt64())
                },
                action: {}
            )
        case let .avatarPreview(id, name, avatar):
            let size = CGSize(width: 108, height: 108)
            let preview = UIGraphicsImageRenderer(size: size).image { _ in
                let avatarFrame = CGRect(x: 14, y: 14, width: 80, height: 80)
                if let avatar {
                    avatar.draw(in: avatarFrame)
                } else {
                    theme.list.itemHighlightedBackgroundColor.setFill()
                    UIBezierPath(ovalIn: avatarFrame).fill()
                }
                id.flatMap(SidegramAvatarDecoration.image(for:))?.draw(in: CGRect(origin: .zero, size: size))
            }
            return ItemListTextItem(presentationData: presentationData, text: .plain(name), sectionId: section, textAlignment: .center, headerImage: preview)
        case let .nameplatePreview(style, name, avatar):
            let size = CGSize(width: 330, height: 56)
            let preview = UIGraphicsImageRenderer(size: size).image { renderer in
                let bounds = CGRect(origin: .zero, size: size)
                UIBezierPath(roundedRect: bounds, cornerRadius: 10).addClip()
                theme.list.itemBlocksBackgroundColor.setFill()
                UIRectFill(bounds)
                if let image = style?.image {
                    drawSidegramPreviewArtwork(image, in: bounds, width: 208, height: bounds.height, context: renderer.cgContext)
                }
                avatar?.draw(in: CGRect(x: 10, y: 9, width: 38, height: 38))
                (name as NSString).draw(with: CGRect(x: 58, y: 18, width: 258, height: 24), options: [.truncatesLastVisibleLine], attributes: [.font: UIFont.systemFont(ofSize: 16, weight: .semibold), .foregroundColor: theme.list.itemPrimaryTextColor], context: nil)
            }
            return ItemListTextItem(presentationData: presentationData, text: .plain("Предпросмотр"), sectionId: section, textAlignment: .center, headerImage: preview, wideHeaderImage: true)
        case let .badge(style, selected):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: selected ? "\(style.title) ✓" : style.title, titleMaximumNumberOfLines: 0, titleIcon: style.image(), label: "", sectionId: section, style: .blocks, disclosureStyle: .none, action: { activate(stableId) })
        }
    }
}

public func sidegramSettingsController(context: AccountContext, openGiftCustomizer: @escaping () -> Void, openProfileCustomizer: @escaping () -> Void, openChats: @escaping () -> Void) -> ViewController {
    return makeSidegramSettingsController(context: context, screen: .main, openGiftCustomizer: openGiftCustomizer, openProfileCustomizer: openProfileCustomizer, openChats: openChats)
}

func sidegramRecentActionsController(context: AccountContext, peerId: EnginePeer.Id?) -> ViewController {
    return SidegramRecentActionsViewController(context: context, peerId: peerId)
}

private final class SidegramRecentActionsViewController: ViewController, UITableViewDataSource, UISearchBarDelegate {
    private enum Row {
        case date(String)
        case event(SidegramRecentActions.Entry)
    }

    private let context: AccountContext
    private let peerId: EnginePeer.Id?
    private let presentation: PresentationData
    private let table = UITableView(frame: .zero, style: .plain)
    private let searchBar = UISearchBar()
    private let filterButton = UIButton(type: .system)
    private let infoButton = UIButton(type: .system)
    private let subscription = MetaDisposable()
    private var records: [SidegramRecentActions.Entry] = []
    private var rows: [Row] = []
    private var filter: SidegramRecentActions.Entry.Kind?
    private var query = ""
    private var searching = false
    private var currentLayout: ContainerViewLayout?

    init(context: AccountContext, peerId: EnginePeer.Id?) {
        self.context = context
        self.peerId = peerId
        self.presentation = context.sharedContext.currentPresentationData.with { $0 }
        super.init(navigationBarPresentationData: NavigationBarPresentationData(presentationData: self.presentation))
        self._hasGlassStyle = true
        self.statusBar.statusBarStyle = self.presentation.theme.rootController.statusBarStyle.style
        self.navigationItem.title = "Локальный журнал"
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(
            image: UIImage(systemName: "magnifyingglass"), style: .plain,
            target: self, action: #selector(self.toggleSearch)
        )
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.subscription.dispose()
    }

    override func loadDisplayNode() {
        self.displayNode = ASDisplayNode()
        self.displayNode.backgroundColor = self.presentation.theme.list.plainBackgroundColor
        self.table.backgroundColor = .clear
        self.table.dataSource = self
        self.table.separatorStyle = .none
        self.table.allowsSelection = false
        self.table.contentInsetAdjustmentBehavior = .never
        self.table.keyboardDismissMode = .onDrag
        self.table.estimatedRowHeight = 65.0
        self.table.rowHeight = UITableView.automaticDimension
        self.table.register(SidegramRecentActionCell.self, forCellReuseIdentifier: "event")
        self.displayNode.view.addSubview(self.table)

        self.searchBar.delegate = self
        self.searchBar.placeholder = "Поиск по журналу"
        self.searchBar.searchBarStyle = .minimal
        self.searchBar.isHidden = true
        self.displayNode.view.addSubview(self.searchBar)

        for button in [self.filterButton, self.infoButton] {
            button.backgroundColor = self.presentation.theme.list.itemBlocksBackgroundColor
            button.tintColor = self.presentation.theme.list.itemPrimaryTextColor
            button.layer.cornerRadius = 19.0
            button.layer.cornerCurve = .continuous
            self.displayNode.view.addSubview(button)
        }
        self.filterButton.setTitle("Все действия", for: .normal)
        self.filterButton.addTarget(self, action: #selector(self.showFilters), for: .touchUpInside)
        self.infoButton.setImage(UIImage(systemName: "questionmark.circle"), for: .normal)
        self.infoButton.accessibilityLabel = "О локальном журнале"
        self.infoButton.addTarget(self, action: #selector(self.showInfo), for: .touchUpInside)
        self.displayNodeDidLoad()

        self.subscription.set((SidegramRecentActions.history(accountId: self.context.account.peerId, peerId: self.peerId)
        |> deliverOnMainQueue).start(next: { [weak self] records in
            guard let self else { return }
            self.records = records.sorted { $0.timestamp < $1.timestamp }
            self.refreshRows(scrollToEnd: self.rows.isEmpty || self.isNearEnd)
        }))
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        let followEnd = self.currentLayout == nil || self.isNearEnd
        self.currentLayout = layout
        self.updateFrames(layout, followEnd: followEnd)
    }

    private var isNearEnd: Bool {
        return self.table.contentSize.height + self.table.contentInset.bottom
            - self.table.bounds.height - self.table.contentOffset.y < 56.0
    }

    private func updateFrames(_ layout: ContainerViewLayout, followEnd: Bool) {
        let headerHeight = self.navigationLayout(layout: layout).navigationFrame.maxY
        let insets = layout.insets(options: [.input])
        let left = layout.safeInsets.left
        let width = max(0.0, layout.size.width - left - layout.safeInsets.right)
        let searchHeight: CGFloat = self.searching ? 48.0 : 0.0
        let footerY = layout.size.height - insets.bottom - 49.0
        self.searchBar.frame = CGRect(x: left + 8.0, y: headerHeight, width: max(0.0, width - 16.0), height: searchHeight)
        self.filterButton.frame = CGRect(x: left + (width - 164.0) / 2.0, y: footerY, width: 164.0, height: 38.0)
        self.infoButton.frame = CGRect(x: left + width - 54.0, y: footerY, width: 38.0, height: 38.0)
        let tableTop = headerHeight + searchHeight
        self.table.frame = CGRect(x: left, y: tableTop, width: width, height: max(0.0, footerY - tableTop - 4.0))
        self.alignTable(followEnd: followEnd)
    }

    private func alignTable(followEnd: Bool) {
        guard self.table.bounds.height > 0 else { return }
        self.table.layoutIfNeeded()
        let bottom: CGFloat = 6.0
        let top = max(0.0, self.table.bounds.height - self.table.contentSize.height - bottom)
        self.table.contentInset = UIEdgeInsets(top: top, left: 0.0, bottom: bottom, right: 0.0)
        if followEnd {
            let end = max(-top, self.table.contentSize.height + bottom - self.table.bounds.height)
            self.table.setContentOffset(CGPoint(x: 0.0, y: end), animated: false)
        }
    }

    private func refreshRows(scrollToEnd: Bool) {
        var rows: [Row] = []
        let calendar = Calendar.current
        var previousDay: Date?
        for record in self.records where self.filter == nil || self.filter == record.kind {
            if !self.query.isEmpty && ![record.text, record.chatTitle, record.author ?? ""].contains(where: {
                $0.localizedCaseInsensitiveContains(self.query)
            }) { continue }
            let date = Date(timeIntervalSince1970: TimeInterval(record.timestamp))
            let day = calendar.startOfDay(for: date)
            if day != previousDay {
                let title = calendar.isDateInToday(day) ? "Сегодня" : day.formatted(date: .abbreviated, time: .omitted)
                rows.append(.date(title))
                previousDay = day
            }
            rows.append(.event(record))
        }
        self.rows = rows
        self.table.reloadData()
        self.alignTable(followEnd: scrollToEnd)
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.rows.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "event", for: indexPath) as! SidegramRecentActionCell
        let theme = self.presentation.theme
        switch self.rows[indexPath.row] {
        case let .date(title):
            cell.update(caption: title, text: nil, primary: theme.list.itemPrimaryTextColor,
                        secondary: theme.list.itemSecondaryTextColor, fill: theme.list.itemBlocksBackgroundColor)
        case let .event(record):
            let time = Date(timeIntervalSince1970: TimeInterval(record.timestamp)).formatted(date: .omitted, time: .shortened)
            let chat = self.peerId == nil ? record.chatTitle : nil
            if record.kind == .service {
                let caption = [chat, record.text, time].compactMap { $0 }.joined(separator: " · ")
                cell.update(caption: caption, text: nil, primary: theme.list.itemSecondaryTextColor,
                            secondary: theme.list.itemSecondaryTextColor, fill: .clear)
            } else {
                let author = record.archivedAuthor
                let name = record.author ?? "Автор неизвестен"
                let caption = [chat, "Сообщение удалено"].compactMap { $0 }.joined(separator: " · ")
                let colors = theme.chat.message.incoming
                let photo = record.photoPreview.flatMap { UIImage(data: $0) }
                cell.update(caption: caption, text: photo == nil ? record.text : record.photoCaption, photo: photo, time: time, primary: colors.primaryTextColor,
                            secondary: colors.secondaryTextColor, fill: colors.bubble.withoutWallpaper.fill.first ?? theme.list.itemBlocksBackgroundColor)
                cell.updateAuthor(context: self.context, theme: theme, peer: author, name: name)
            }
        }
        return cell
    }

    @objc private func toggleSearch() {
        self.searching.toggle()
        self.searchBar.isHidden = !self.searching
        if let layout = self.currentLayout {
            self.updateFrames(layout, followEnd: true)
        }
        if self.searching {
            self.searchBar.becomeFirstResponder()
        } else {
            self.searchBar.resignFirstResponder()
            self.searchBar.text = nil
            self.query = ""
            self.refreshRows(scrollToEnd: true)
        }
    }

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        self.query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        self.refreshRows(scrollToEnd: true)
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
    }

    @objc private func showFilters() {
        self.searchBar.resignFirstResponder()
        let alert = UIAlertController(title: "Фильтр журнала", message: nil, preferredStyle: .alert)
        let choices: [(String, SidegramRecentActions.Entry.Kind?)] = [
            ("Все действия", nil), ("Удалённые сообщения", .deleted), ("Системные сообщения", .service)
        ]
        for (title, kind) in choices {
            alert.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                guard let self else { return }
                self.filter = kind
                self.filterButton.setTitle(kind == nil ? title : "Фильтр включён", for: .normal)
                self.filterButton.accessibilityValue = title
                self.refreshRows(scrollToEnd: true)
            })
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        self.present(alert, animated: true)
    }

    @objc private func showInfo() {
        let alert = UIAlertController(title: "Локальный журнал",
                                      message: "Sidegram показывает сохранённые на этом устройстве события за последние 7 дней.",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        self.present(alert, animated: true)
    }
}

private final class SidegramRecentActionCell: UITableViewCell {
    private let caption = UILabel()
    private let message = UILabel()
    private let bubble = UIView()
    private let timestamp = UILabel()
    private let avatar = AvatarNode(font: Font.semibold(13.0))
    private let avatarHost = UIView()
    private let photoView = UIImageView()
    private let photoContainer = UIView()
    private var photoWidth: NSLayoutConstraint?
    private let authorLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        self.backgroundColor = .clear
        self.caption.numberOfLines = 0
        self.caption.textAlignment = .center
        self.caption.font = .preferredFont(forTextStyle: .footnote)
        self.caption.adjustsFontForContentSizeCategory = true
        self.message.numberOfLines = 0
        self.message.font = .preferredFont(forTextStyle: .body)
        self.message.adjustsFontForContentSizeCategory = true
        self.bubble.layer.cornerRadius = 14.0
        self.bubble.layer.cornerCurve = .continuous

        let bubbleRow = UIView()
        self.bubble.translatesAutoresizingMaskIntoConstraints = false
        self.timestamp.translatesAutoresizingMaskIntoConstraints = false
        self.timestamp.font = .preferredFont(forTextStyle: .caption2)
        self.timestamp.textAlignment = .right
        self.bubble.addSubview(self.timestamp)
        bubbleRow.addSubview(self.bubble)
        self.avatarHost.translatesAutoresizingMaskIntoConstraints = false
        self.avatarHost.addSubview(self.avatar.view)
        self.avatar.frame = CGRect(x: 0.0, y: 0.0, width: 32.0, height: 32.0)
        bubbleRow.addSubview(self.avatarHost)
        self.authorLabel.translatesAutoresizingMaskIntoConstraints = false
        self.authorLabel.font = .preferredFont(forTextStyle: .footnote)
        self.authorLabel.numberOfLines = 1
        self.bubble.addSubview(self.authorLabel)
        let stack = UIStackView(arrangedSubviews: [self.caption, bubbleRow])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 5.0
        stack.translatesAutoresizingMaskIntoConstraints = false
        self.photoView.contentMode = .scaleAspectFit
        self.photoView.layer.cornerRadius = 8.0
        self.photoView.clipsToBounds = true
        let photoContainer = self.photoContainer
        photoContainer.addSubview(self.photoView)
        self.photoView.translatesAutoresizingMaskIntoConstraints = false
        let photoHeight = photoContainer.heightAnchor.constraint(equalToConstant: 150.0)
        photoHeight.priority = .defaultHigh
        let photoWidth = photoContainer.widthAnchor.constraint(greaterThanOrEqualToConstant: 150.0)
        photoWidth.priority = .defaultHigh
        self.photoWidth = photoWidth
        let body = UIStackView(arrangedSubviews: [photoContainer, self.message])
        body.axis = .vertical
        body.spacing = 4.0
        body.translatesAutoresizingMaskIntoConstraints = false
        self.bubble.addSubview(body)
        self.contentView.addSubview(stack)
        let bubbleBottom = self.bubble.bottomAnchor.constraint(equalTo: bubbleRow.bottomAnchor)
        bubbleBottom.priority = .defaultHigh
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: self.contentView.topAnchor, constant: 5.0),
            stack.bottomAnchor.constraint(equalTo: self.contentView.bottomAnchor, constant: -5.0),
            stack.leadingAnchor.constraint(equalTo: self.contentView.leadingAnchor, constant: 16.0),
            stack.trailingAnchor.constraint(equalTo: self.contentView.trailingAnchor, constant: -16.0),
            self.caption.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor),
            bubbleRow.widthAnchor.constraint(equalTo: stack.widthAnchor),
            self.bubble.widthAnchor.constraint(lessThanOrEqualTo: bubbleRow.widthAnchor, multiplier: 0.84),
            self.bubble.topAnchor.constraint(equalTo: bubbleRow.topAnchor),
            bubbleBottom,
            self.avatarHost.leadingAnchor.constraint(equalTo: bubbleRow.leadingAnchor),
            self.avatarHost.bottomAnchor.constraint(equalTo: self.bubble.bottomAnchor),
            self.avatarHost.widthAnchor.constraint(equalToConstant: 32.0),
            self.avatarHost.heightAnchor.constraint(equalToConstant: 32.0),
            self.bubble.leadingAnchor.constraint(equalTo: self.avatarHost.trailingAnchor, constant: 8.0),
            self.bubble.trailingAnchor.constraint(lessThanOrEqualTo: bubbleRow.trailingAnchor),
            self.authorLabel.topAnchor.constraint(equalTo: self.bubble.topAnchor, constant: 8.0),
            self.authorLabel.leadingAnchor.constraint(equalTo: body.leadingAnchor),
            self.authorLabel.trailingAnchor.constraint(equalTo: body.trailingAnchor),
            body.topAnchor.constraint(equalTo: self.authorLabel.bottomAnchor, constant: 3.0),
            self.timestamp.topAnchor.constraint(equalTo: body.bottomAnchor, constant: 3.0),
            self.timestamp.trailingAnchor.constraint(equalTo: body.trailingAnchor),
            self.timestamp.leadingAnchor.constraint(greaterThanOrEqualTo: body.leadingAnchor),
            self.timestamp.bottomAnchor.constraint(equalTo: self.bubble.bottomAnchor, constant: -6.0),
            body.leadingAnchor.constraint(equalTo: self.bubble.leadingAnchor, constant: 12.0),
            body.trailingAnchor.constraint(equalTo: self.bubble.trailingAnchor, constant: -12.0),
            photoHeight,
            self.photoView.leadingAnchor.constraint(equalTo: photoContainer.leadingAnchor),
            self.photoView.trailingAnchor.constraint(equalTo: photoContainer.trailingAnchor),
            self.photoView.topAnchor.constraint(equalTo: photoContainer.topAnchor),
            self.photoView.bottomAnchor.constraint(equalTo: photoContainer.bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateAuthor(context: AccountContext, theme: PresentationTheme, peer: EnginePeer?, name: String) {
        self.authorLabel.text = name
        self.authorLabel.textColor = theme.list.itemAccentColor
        if let peer {
            self.avatar.setPeerV2(context: context, theme: theme, peer: peer, displayDimensions: CGSize(width: 32, height: 32))
        } else {
            self.avatar.setCustomLetters(Array(name.prefix(1)).map(String.init))
        }
    }

    func update(caption: String, text: String?, photo: UIImage? = nil, time: String? = nil, primary: UIColor, secondary: UIColor, fill: UIColor) {
        self.photoView.image = photo
        self.photoContainer.isHidden = photo == nil
        self.photoWidth?.isActive = photo != nil
        self.message.isHidden = text?.isEmpty != false
        self.timestamp.text = time
        self.timestamp.textColor = secondary
        self.caption.text = caption
        self.caption.textColor = text == nil && photo == nil ? primary : secondary
        self.message.text = text
        self.message.textColor = primary
        self.bubble.backgroundColor = fill
        self.bubble.superview?.isHidden = photo == nil && text?.isEmpty != false
    }
}

private enum SidegramSettingsPage {
    case main, functions, appearance, ghost, avatarDecorations, memberBackground, replyBackground, badge, deletedMessages, messageArchive

    var title: String {
        switch self {
        case .main: return ""
        case .functions: return "Функции Sidegram"
        case .appearance: return "Внешний вид"
        case .ghost: return "Режим призрака"
        case .avatarDecorations: return "Украшения аватара"
        case .memberBackground: return "Фон в списке участников"
        case .replyBackground: return "Фон в окошке ответа"
        case .badge: return "Бейджик"
        case .deletedMessages: return "Удалённые сообщения"
        case .messageArchive: return "Архив сообщений"
        }
    }
}

private final class SidegramRoleColorPickerDelegate: NSObject, UIColorPickerViewControllerDelegate {
    private let apply: (UInt32) -> Void

    init(role: SidegramRoleColor, refresh: @escaping () -> Void) {
        self.apply = { rgb in
            if role.rgb != rgb {
                role.rgb = rgb
                refresh()
            }
        }
    }

    init(apply: @escaping (UInt32) -> Void) {
        self.apply = apply
    }

    func colorPickerViewController(_ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
        if !continuously {
            self.save(color)
        }
    }

    func colorPickerViewControllerDidFinish(_ viewController: UIColorPickerViewController) {
        self.save(viewController.selectedColor)
    }

    private func save(_ color: UIColor) {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return }
        let components = [red, green, blue].map { UInt32((min(1, max(0, $0)) * 255).rounded()) }
        let rgb = (components[0] << 16) | (components[1] << 8) | components[2]
        self.apply(rgb)
    }
}

private let sidegramVisibilityRows: [(id: Int32, section: Int32, option: SidegramVisibilityOption, title: String)] = [
    (310, 4, .settingsPhone, "Скрывать номер в настройках"),
    (311, 5, .advertisingPosts, "Скрывать рекламные посты"),
    (313, 5, .sponsoredMessages, "Скрывать спонсорские сообщения"),
    (315, 6, .recordingButton, "Скрыть микрофон и камеру кружков"),
    (316, 6, .pinnedBanner, "Скрыть плашку закрепа"),
    (317, 6, .composerGift, "Скрыть подарок в поле ввода"),
    (318, 6, .birthdays, "Скрыть дни рождения"),
    (319, 6, .recommendations, "Скрыть похожие каналы"),
    (320, 6, .joinedChannelRecommendations, "Подборка в канале после вступления"),
    (321, 6, .profileSimilarChannels, "Вкладка в профиле канала"),
    (322, 6, .profileSimilarBots, "Похожие боты"),
    (323, 6, .proxySponsor, "Скрыть спонсорский канал прокси"),
    (324, 6, .profilePhones, "Скрыть номер во всех профилях")
]

private final class SidegramDeletedOpacityPicker: UIViewController {
    private let valueLabel = UILabel()
    private let sampleLabel = UILabel()
    private let slider = UISlider()
    private let onChange: () -> Void

    init(onChange: @escaping () -> Void) {
        self.onChange = onChange
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        return nil
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Прозрачность"
        self.view.backgroundColor = .systemGroupedBackground
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(self.close))
        self.valueLabel.font = .preferredFont(forTextStyle: .headline)
        self.valueLabel.textAlignment = .center
        self.sampleLabel.text = "Удалено\nПример сообщения"
        self.sampleLabel.textAlignment = .center
        self.sampleLabel.numberOfLines = 0
        self.slider.minimumValue = 10
        self.slider.maximumValue = 100
        self.slider.value = Float(SidegramMessageArchive.opacity)
        self.slider.accessibilityLabel = "Прозрачность удалённых сообщений"
        self.slider.addTarget(self, action: #selector(self.valueChanged), for: .valueChanged)
        let stack = UIStackView(arrangedSubviews: [self.valueLabel, self.slider, self.sampleLabel])
        stack.axis = .vertical
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.topAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: self.view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: self.view.layoutMarginsGuide.trailingAnchor)
        ])
        self.valueChanged()
    }

    @objc private func valueChanged() {
        let opacity = Int(self.slider.value.rounded())
        self.valueLabel.text = "\(opacity)%"
        self.sampleLabel.alpha = CGFloat(opacity) / 100
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        let opacity = Int(self.slider.value.rounded())
        if SidegramMessageArchive.opacity != opacity {
            SidegramMessageArchive.opacity = opacity
            self.onChange()
        }
    }

    @objc private func close() {
        self.dismiss(animated: true)
    }
}

private let sidegramMessageOptions: [(SidegramMessageArchiveOption, String, String)] = [
    (.keepChatOpen, "Оставаться в чате после бана", "Открытый чат не закрывается автоматически. Доступ к истории зависит от Telegram."),
    (.saveDeleted, "Сохранять удалённые сообщения в архив", "Записывает уже полученный текст в локальный архив, который можно экспортировать."),
    (.showDeleted, "Показывать удалённые сообщения", "Уже полученный текст отмечается как удалённый в истории чата."),
    (.showOriginal, "Показывать оригинал изменённых сообщений", "Сохраняет исходный текст при получении правки и добавляет его в меню сообщения."),
    (.strikeOriginal, "Показывать зачёркнутый оригинал", "Добавляет исходный текст под текущей версией сообщения."),
    (.sendOnReturn, "Отправлять по кнопке ввода", "Кнопка ввода отправляет подготовленное сообщение."),
    (.summarize, "Добавлять краткое содержание в меню", "Показывает пункт, когда для сообщения доступно краткое содержание Telegram."),
    (.hideOwnDeleted, "Не показывать мои удалённые сообщения", "Скрывает собственные удалённые сообщения."),
    (.hideOwnOriginal, "Не показывать оригинал моих правок", "Скрывает исходные версии собственных сообщений."),
    (.hideBotOriginal, "Не показывать оригинал правок ботов", "Скрывает исходные версии сообщений ботов."),
    (.hideBotDeleted, "Не показывать удалённые сообщения ботов", "Скрывает удалённые сообщения ботов.")
]

private func makeSidegramSettingsController(context: AccountContext, screen: SidegramSettingsPage, openGiftCustomizer: @escaping () -> Void, openProfileCustomizer: @escaping () -> Void, openChats: @escaping () -> Void, changes: ValuePipe<Void> = ValuePipe()) -> ViewController {
    var pushPage: ((SidegramSettingsPage) -> Void)?
    var openGiftManager: (() -> Void)?
    var openRecentActions: (() -> Void)?
    var selectMentionException: (() -> Void)?
    var pushTabBar: (() -> Void)?
    var pushStorage: (() -> Void)?
    var roleColorPickerDelegate: SidegramRoleColorPickerDelegate?
    let mentionContainerPath = context.sharedContext.applicationBindings.containerPath
    let mentionAccountId = context.account.peerId
    func updateMentionSettings(_ update: (inout SidegramMentionNotifications) -> Void) {
        var settings = SidegramMentionNotifications.load(containerPath: mentionContainerPath, accountId: mentionAccountId)
        update(&settings)
        do {
            try settings.save(containerPath: mentionContainerPath, accountId: mentionAccountId)
            changes.putNext(())
        } catch {
            let alert = UIAlertController(title: "Не удалось сохранить настройку", message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            context.sharedContext.mainWindow?.presentNative(alert)
        }
    }
    let appearanceSync = SidegramAppearanceSync.shared
    var appearanceLinkRequestInFlight = false

    let ghostAccountId = context.account.peerId
    let ghostOptions: [(SidegramGhostOption, String)] = [
        (.messages, "Не отмечать сообщения прочитанными"),
        (.stories, "Не отмечать истории просмотренными"),
        (.online, "Не показывать «В сети»"),
        (.typing, "Не показывать набор текста"),
        (.protectViewOnce, "Не открывать одноразовые медиа"),
        (.revealOnSend, "Раскрываться при отправке"),
        (.autoOffline, "Автоматически возвращаться в режим призрака")
    ]
    let defaults = UserDefaults.standard
    let decorationKey = SidegramAvatarDecoration.selectionKey(peerId: context.account.peerId.toInt64())
    let peer = context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.Peer(id: context.account.peerId))

    let previewAvatar = peer
    |> mapToSignal { ownPeer -> Signal<UIImage?, NoError> in
        guard screen == .memberBackground || screen == .avatarDecorations, let ownPeer else {
            return .single(nil)
        }
        let size: CGFloat = screen == .avatarDecorations ? 108.0 : 68.0
        return .single(nil) |> then(peerAvatarCompleteImage(account: context.account, peer: ownPeer, size: CGSize(width: size, height: size)))
    }

    let signal = combineLatest(context.sharedContext.presentationData, .single(()) |> then(changes.signal()), SidegramGhostOption.updates, peer, previewAvatar)
    |> deliverOnMainQueue
    |> map { presentation, _, _, ownPeer, avatar -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let theme = presentation.theme
        func row(_ id: Int32, _ section: Int32, _ content: SidegramMenuEntry.Content) -> SidegramMenuEntry {
            SidegramMenuEntry(stableId: id, section: section, theme: theme, content: content)
        }
        let decorationId = defaults.string(forKey: decorationKey)
        let name = ownPeer?.displayTitle(strings: presentation.strings, displayOrder: presentation.nameDisplayOrder) ?? "Мой профиль"
        let plate = SidegramMemberNameplate.selected(for: context)
        let storedReply = SidegramReplyBackground.selected(for: context)
        let reply: SidegramReplyBackground = storedReply == .clean ? .standard : storedReply
        let replyPlate = SidegramReplyBackground.nameplateIdentifier(for: context).flatMap(SidegramMemberNameplate.init(rawValue:))
        var entries: [SidegramMenuEntry] = []
        let mentions = screen == .functions
            ? SidegramMentionNotifications.load(containerPath: mentionContainerPath, accountId: mentionAccountId)
            : SidegramMentionNotifications()
        let mentionExceptions = mentions.exceptions.sorted { lhs, rhs in
            lhs.value == rhs.value ? lhs.key < rhs.key : lhs.value.localizedStandardCompare(rhs.value) == .orderedAscending
        }

        switch screen {
        case .main:
            entries = [
                row(0, 0, .brand),
                row(10, 1, .row("Функции Sidegram", "", "sidegram", false)),
                row(50, 1, .row("Профиль", "Юзернейм, номер, значок", "person.crop.circle", false)),
                row(60, 1, .row("Внешний вид", "", "paintbrush", false)),
                row(300, 1, .row("Медиа", "Камера, кружки и ввод цены", "camera", false))
            ]
        case .functions:
            let premium = LocalProfileAppearance.load(peerId: ghostAccountId.toInt64()).localPremiumEnabled == true
            let decoration = SidegramAvatarDecoration.catalog.first { $0.id == decorationId }
            entries = [
                row(11, 0, .row("Подарки", "", "gift", false)),
                row(55, 0, .toggle("Менеджер подарков", SidegramGiftFeature.manager.enabled)),
                row(56, 0, .toggle("Пресеты видимости подарков", SidegramGiftFeature.presets.enabled)),
                row(930, 4, .toggle("Новые личные чаты без звука и в архив", defaults.bool(forKey: "Sidegram.ArchiveNewPrivateChats"))),
                row(44, 0, .toggle("Мультиотправка подарков", SidegramGiftSendingSettings.multipleGifts)),
                row(43, 0, .giftAddressLabel(SidegramGiftAddressSettings.label(accountPeerId: ghostAccountId.toInt64()) ?? "")),
                row(900, 0, .note("Оформление, мультиотправка, управление подарками и пресеты видимости.")),
                row(12, 1, .row("Украшения аватара", decoration?.title ?? "", "sparkles", false)),
                row(45, 1, .row("Фон в списке участников", plate?.title ?? "", "person.2", false)),
                row(65, 1, .row("Фон в окошке ответа", reply == .nameplate ? (replyPlate?.title ?? reply.title) : reply.title, "arrowshape.turn.up.left", false)),
                row(901, 1, .note("Выбирай оформление аватарки, своей строки среди участников и ответов на свои сообщения.")),
                row(41, 2, .toggle("Face ID при отправке подарков", SidegramFaceID.gift.isEnabled)),
                row(42, 2, .toggle("Face ID при смене аккаунта", SidegramFaceID.accountSwitch.isEnabled)),
                row(902, 2, .note("Запрашивает Face ID при отправке подарков и переключении аккаунта.")),
                row(81, 3, .toggle("Локальный Telegram Premium", premium)),
                row(903, 3, .note("Эмодзи-статус можно выбрать в меню своего профиля.")),
                row(49, 4, .row("Режим призрака", SidegramGhostOption.enabled.value(ghostAccountId) ? "Включён" : "", "eye.slash", false)),
                row(51, 4, .row("Удалённые сообщения", "", "archivebox", false)),
                row(904, 4, .note("Настраивай режим призрака, локальный архив сообщений и историю правок.")),
                row(922, 7, .toggle("Показывать, что я слушаю", SidegramListeningPresence.isEnabled(for: context.account.peerId))),
                row(923, 7, .note("Показывает текущий трек и прогресс в твоём профиле Sidegram. Треки из открытых каналов можно слушать вместе.")),
                row(919, 6, .toggle("Скачивать TikTok по ссылке", UserDefaults.standard.bool(forKey: "Sidegram.DownloadTikTok"))),
                row(52, 5, .toggle("Больше функций у админов", SidegramDisplayOption.moreChannelAdminTools.enabled)),
                row(905, 5, .note("Показывает администраторам канала списки участников и недавние действия. Заявки и ссылки доступны с правом приглашать."))
            ]
            if SidegramGiftFeature.manager.enabled {
                entries.append(row(57, 0, .row("Открыть менеджер подарков", "", "square.grid.2x2", false)))
            }
            if appearanceSync.canPublish(context.account.peerId) {
                entries.append(row(29613, 8, .note("Когда меняешь украшения или цвета, Sidegram автоматически публикует оформление для других пользователей Sidegram.")))
            } else {
                entries.append(row(29611, 8, .row("Подтвердить аккаунт Telegram", "", "person.badge.checkmark", false)))
                entries.append(row(29613, 8, .note("При первом выборе оформления Sidegram автоматически подтверждает аккаунт через бота. Новый служебный диалог убирается после подтверждения.")))
            }
            entries.append(row(29600, 7, .toggle("Локальные недавние действия", SidegramRecentActions.enabled)))
            entries.append(row(29601, 7, .row("Журнал всех чатов", "", "clock.arrow.circlepath", false)))
            entries.append(row(29602, 7, .destructive("Очистить кэш недавних действий")))
            entries.append(row(29603, 7, .note("Сохраняет удалённые и системные сообщения в группах и каналах, где у тебя нет прав администратора. Записывает события, пока приложение открыто и получает обновления. Записи хранятся до 7 дней.")))
            entries.append(row(29500, 6, .sectionTitle("Уведомления")))
            entries.append(row(29501, 6, .toggle("Скрывать уведомления об @упоминаниях", mentions.isEnabled)))
            if mentions.isEnabled {
                entries.append(row(29502, 6, .row("Добавить исключение", "", "plus.circle", false)))
                for (index, exception) in mentionExceptions.enumerated() {
                    entries.append(row(30000 + Int32(index), 6, .row(exception.value, "Удалить", "bell", false)))
                }
                entries.append(row(Int32.max, 6, .note("В исключениях уведомления об упоминаниях приходят по обычным настройкам чата.")))
            }
        case .avatarDecorations:
            entries = [
                row(13, 0, .avatarPreview(decorationId, name, avatar)),
                row(14, 1, .radio("Без украшения", decorationId == nil)),
                row(39, 2, .toggle("Анимация украшений", SidegramAvatarDecoration.animationEnabled(peerId: ghostAccountId.toInt64()))),
                row(40, 2, .toggle("Скрыть украшение в Избранном", SidegramAvatarDecoration.hidesInSavedMessages(peerId: ghostAccountId.toInt64())))
            ]
            let decorations = SidegramAvatarDecoration.catalog
            for start in stride(from: 0, to: decorations.count, by: 3) {
                let end = min(start + 3, decorations.count)
                entries.append(row(1200 + Int32(start), 1, .avatarDecorations(Array(decorations[start..<end]), decorationId)))
            }
        case .memberBackground:
            entries = [row(46, 0, .nameplatePreview(plate, name, avatar)), row(47, 1, .radio("Без фона", plate == nil))]
            for (index, style) in SidegramMemberNameplate.allCases.enumerated() {
                entries.append(row(SidegramMenuEntry.nameplateOptionId(index), 1, .nameplateChoice(style, plate == style)))
            }
        case .replyBackground:
            entries = [row(69, 0, .replyPreview(reply == .nameplate ? replyPlate : nil, name))]
            for mode in [.standard, .nameplate] as [SidegramReplyBackground] {
                entries.append(row(66 + Int32(mode.rawValue), 1, .radio(mode.title, mode == reply)))
            }
            for (index, style) in SidegramMemberNameplate.allCases.enumerated() {
                entries.append(row(SidegramMenuEntry.nameplateOptionId(index, forReply: true), 2, .nameplateChoice(style, reply == .nameplate && style == replyPlate)))
            }
        case .badge:
            entries = SidegramBadgeStyle.allCases.map { row(201 + Int32($0.rawValue), 0, .badge($0, $0 == .selected)) }
        case .deletedMessages:
            for (index, option) in sidegramMessageOptions.enumerated() {
                let id = 2000 + Int32(index) * 2
                entries.append(row(id, Int32(index), .toggle(option.1, option.0.enabled)))
                entries.append(row(id + 1, Int32(index), .note(option.2)))
            }
            entries += [
                row(2030, 11, .row("Прозрачность удалённых сообщений", "\(SidegramMessageArchive.opacity)%", "circle.lefthalf.filled", false)),
                row(2031, 11, .toggle("Локальное изменение сообщений", SidegramDisplayOption.editMessagesLocally.enabled)),
                row(2032, 11, .note("Управляет видом удалённого текста и доступом к локальному редактору.")),
                row(2033, 12, .row("Открыть архив", "", "archivebox", false)),
                row(2034, 12, .row("Экспортировать архив", "", "square.and.arrow.up", false)),
                row(2035, 12, .note("Файл содержит локально сохранённый текст и время сообщений.")),
                row(2036, 13, .destructive("Очистить кэш удалённых сообщений")),
                row(2037, 13, .destructive("Очистить кэш изменённых сообщений")),
                row(2038, 13, .row("Управление кэшем приложения", "", "internaldrive", false)),
                row(2039, 13, .note("Очистка архива удаляет локальные копии. Медиа и временные файлы очищаются через управление хранилищем."))
            ]
        case .messageArchive:
            let records = SidegramMessageArchive.entries(accountId: ghostAccountId).filter {
                switch $0.kind {
                case .deleted:
                    return !($0.isOwn && SidegramMessageArchiveOption.hideOwnDeleted.enabled) && !($0.isBot && SidegramMessageArchiveOption.hideBotDeleted.enabled)
                case .edited:
                    return !($0.isOwn && SidegramMessageArchiveOption.hideOwnOriginal.enabled) && !($0.isBot && SidegramMessageArchiveOption.hideBotOriginal.enabled)
                }
            }
            if records.isEmpty {
                entries = [row(2100, 0, .note("Архив пуст."))]
            } else {
                for (index, record) in records.suffix(100).reversed().enumerated() {
                    let date = Date(timeIntervalSince1970: TimeInterval(record.timestamp)).formatted(date: .abbreviated, time: .shortened)
                    let kind = record.kind == .deleted ? "Удалено" : "Исходный текст"
                    entries.append(row(2100 + Int32(index), Int32(index), .note("\(kind) · \(date)\n\(record.text)")))
                }
            }
        case .appearance, .ghost:
            break
        }
        if screen == .appearance {
            let previousPhoneSetting = LocalProfileAppearance.load(peerId: context.account.peerId.toInt64()).hidePhoneNumber == true
            for entry in sidegramVisibilityRows {
                if (320...322).contains(entry.id) {
                    if SidegramVisibilityOption.recommendations.enabled {
                        entries.append(row(entry.id, entry.section, .radio(entry.title, entry.option.enabled)))
                    }
                } else {
                    let enabled = entry.option == .profilePhones
                        ? SidegramVisibilityOption.hidesProfilePhone(previouslyHidden: previousPhoneSetting)
                        : entry.option.enabled
                    entries.append(row(entry.id, entry.section, .toggle(entry.title, enabled)))
                }
            }
            entries.append(row(312, 5, .row("Ключевые слова рекламы", String(SidegramVisibilityOption.advertisingKeywords.count), "text.magnifyingglass", false)))
            entries.append(row(314, 5, .note("Скрытое не удаляется, его просто не видно.")))

            entries.append(row(78, 0, .toggle("Папки чатов снизу", SidegramDisplayOption.foldersAtBottom.enabled)))
            entries.append(row(82, 3, .toggle("Перелив ников админов и владельцев", SidegramDisplayOption.roleNameShimmer.enabled)))
            entries.append(row(83, 3, .roleColor("Цвет админов", SidegramRoleColor.admin.rgb)))
            entries.append(row(84, 3, .roleColor("Цвет владельца", SidegramRoleColor.owner.rgb)))
            entries.append(row(931, 1, .toggle("Подсвечивать реакции", SidegramDisplayOption.reactionGlow.enabled)))
            entries.append(row(932, 1, .toggle("Скрыть приветствие в пустом чате", SidegramDisplayOption.hideEmptyChatGreeting.enabled)))
            entries.append(row(933, 0, .sectionTitle("Скорость анимаций")))
            let animationSpeed = defaults.object(forKey: "Sidegram.AnimationSpeed") as? Int ?? 2
            for (index, label) in ["Откл.", "Медленно", "Обычно", "Быстро"].enumerated() {
                entries.append(row(934 + Int32(index), 0, .radio(label, animationSpeed == index)))
            }
            entries.append(row(74, 1, .toggle("Секунды в сообщениях", SidegramDisplayOption.messageSeconds.enabled)))
            entries.append(row(75, 0, .toggle("Отключить свайп к камере", SidegramDisplayOption.disableCameraSwipe.enabled)))
            entries.append(row(76, 1, .toggle("Скрыть панель бизнес-бота", SidegramDisplayOption.hideBusinessBot.enabled)))
            entries.append(row(77, 1, .toggle("Время у системных сообщений", SidegramDisplayOption.serviceTime.enabled)))
            entries.append(row(71, 2, .toggle("Показывать значок «В сети»", SidegramAvatarStatusSettings.showOnline)))
            entries.append(row(72, 2, .toggle("Значок блокировки", SidegramAvatarStatusSettings.showBlocked)))
            entries.append(row(64, 0, .row("Нижняя панель", "", "rectangle.bottomthird.inset.filled", false)))
            entries.append(row(61, 0, .toggle("Показывать значок Premium", !defaults.bool(forKey: "Sidegram.HideChatsPremium"))))
            entries.append(row(62, 0, .toggle("Показывать заголовок «Чаты»", !defaults.bool(forKey: "Sidegram.HideChatsTitle"))))
            entries.append(row(63, 0, .row("Бейджик", SidegramBadgeStyle.selected.title, "rectangle.roundedtop", false)))
            entries.append(row(900, 0, .note("Настройки вкладок, папок, списка чатов и бейджика под вырезом экрана.")))
            entries.append(row(901, 1, .note("Меняет отображение времени и панели бизнес-бота в чате.")))
            entries.append(row(73, 2, .toggle("Показывать дату регистрации", SidegramDisplayOption.registrationMonth.enabled)))
            let profileDetails = LocalProfileAppearance.load(peerId: context.account.peerId.toInt64())
            for (index, detail) in SidegramProfileDetail.allCases.enumerated() {
                let enabled: Bool
                switch detail {
                case .registration: enabled = SidegramDisplayOption.registrationMonth.enabled
                case .accountId: enabled = profileDetails.showAccountId == true
                case .datacenter: enabled = profileDetails.showDatacenter == true
                }
                if enabled {
                    entries.append(row(Int32(340 + index), 2, .row(detail.title, detail.placement, "rectangle.on.rectangle", false)))
                }
            }
            entries.append(row(85, 2, .toggle("Меньше текста в профиле", SidegramDisplayOption.hideProfileExtraLabels.enabled)))
            entries.append(row(902, 2, .note("Статусы аватарок, месяц регистрации и подписи полей профиля, включая телефон, описание и адрес.")))
            entries.append(row(920, 2, .toggle("Песня в пузырьке профиля", SidegramDisplayOption.profileMusicBubble.enabled)))
            entries.append(row(921, 2, .toggle("Меньше информации о сети", SidegramDisplayOption.compactPresence.enabled)))
            entries.append(row(915, 2, .sectionTitle("Баланс Telegram")))
            entries.append(row(916, 2, .radio("С цифрой", !SidegramDisplayOption.hideWalletBalanceAmount.enabled)))
            entries.append(row(917, 2, .radio("Без цифры", SidegramDisplayOption.hideWalletBalanceAmount.enabled)))
            let avatarBackground = SidegramDisplayOption.avatarProfileBackground.enabled
            entries.append(row(330, 7, .toggle("Аватарка на фоне профиля", avatarBackground)))
            entries.append(row(331, 7, .ghostToggle("Убрать размытость аватарки", SidegramDisplayOption.sharpAvatarProfileBackground.enabled, avatarBackground)))
            entries.append(row(332, 7, .ghostToggle("Затемнять фон с аватаркой", SidegramDisplayOption.darkAvatarProfileBackground.enabled, avatarBackground)))
            entries.append(row(335, 2, .toggle("Показывать невидимые имена", SidegramDisplayOption.fixInvisibleProfileName.enabled)))
            entries.append(row(336, 7, .toggle("Плавный переход от аватарки", SidegramDisplayOption.profileAvatarFade.enabled)))
            entries.append(row(337, 1, .toggle("Заголовок чата без плашки", SidegramDisplayOption.plainChatHeader.enabled)))
            entries.append(row(338, 1, .toggle("Полное число просмотров в каналах", SidegramDisplayOption.fullChannelViews.enabled)))
            entries.append(row(334, 7, .toggle("Цвет профиля на экране настроек", SidegramDisplayOption.profileColorInSettings.enabled)))
            entries.append(row(907, 7, .note("Окрашивает фон и карточки главного экрана настроек в цвета текущего профиля. Фото используется как фон профиля без выбранного оформления.")))
            entries.append(row(333, 8, .toggle("Цвет подарка на всё окно", SidegramDisplayOption.fullGiftBackground.enabled)))
            entries.append(row(908, 8, .note("Расширяет фон коллекционного подарка на его карточку, включая характеристики и нижнюю кнопку.")))
            entries.append(row(903, 3, .note("Выбранные цвета применяются к переливу ников или к бейджикам ролей.")))
            entries.append(row(904, 4, .note("Скрывает номер телефона в шапке настроек.")))
            entries.append(row(906, 6, .note("Скрывает элементы чата, рекомендации, номер в профилях и спонсорский канал прокси.")))

        }
        let ghostExceptions = SidegramGhostOption.exceptions(ghostAccountId).sorted { $0.key < $1.key }
        if screen == .ghost {
            let enabled = SidegramGhostOption.enabled.value(ghostAccountId)
            entries.append(row(400, 0, .ghostToggle("Режим призрака", enabled, true)))
            entries.append(row(401, 0, .note("Скрывает выбранные действия в этом клиенте. Секретные чаты работают как обычно.")))
            entries.append(row(402, 1, .sectionTitle("Что скрывать")))
            for (index, option) in ghostOptions.enumerated() {
                if index == 5 {
                    entries.append(row(408, 2, .sectionTitle("Поведение")))
                }
                let available = enabled || !ghostExceptions.isEmpty
                entries.append(row(403 + Int32(index) + (index >= 5 ? 1 : 0), index < 5 ? 1 : 2, .ghostToggle(option.1, option.0.value(ghostAccountId), available)))
            }
            entries.append(row(411, 2, .note("При отправке сообщения режим временно отключается. Автовозврат включает его через 10 секунд.")))
            entries.append(row(412, 3, .sectionTitle("Исключения по чатам")))
            if ghostExceptions.isEmpty {
                entries.append(row(413, 3, .note("Исключений нет")))
            }
            entries.append(row(414, 3, .note("Исключения можно добавить через «…» в профиле чата. Статус «В сети» общий для аккаунта. Нажми на исключение, чтобы удалить его.")))
            entries.append(row(415, 4, .sectionTitle("Быстрые действия")))
            entries.append(row(416, 4, .ghostToggle("Кнопка в шапке чатов", SidegramGhostOption.chatListButton.value(ghostAccountId), true)))
            entries.append(row(417, 4, .ghostToggle("Команда на домашнем экране", SidegramGhostOption.homeScreenShortcut.value(ghostAccountId), true)))
            entries.append(row(418, 4, .note("Удерживай иконку Sidegram на домашнем экране, чтобы переключить режим призрака.")))
            for (index, exception) in ghostExceptions.enumerated() {
                entries.append(row(500 + Int32(index), 3, .row(exception.value["title"] ?? exception.key, exception.value["state"] == "on" ? "Включён" : "Выключен", "bubble.left", true)))
            }
        }
        func refresh() {
            changes.putNext(())
        }
        let activate: (Int32) -> Void = { id in
            if let style = SidegramMenuEntry.nameplateOption(id, forReply: true) {
                appearanceSync.withAppearanceSubscription(context: context) {
                    SidegramReplyBackground.selectNameplate(style.rawValue, for: context)
                    SidegramReplyBackground.nameplate.select(for: context)
                    refresh()
                }
                return
            }
            if let style = SidegramMenuEntry.nameplateOption(id) {
                appearanceSync.withAppearanceSubscription(context: context) {
                    defaults.set(style.rawValue, forKey: SidegramMemberNameplate.key(for: context))
                    appearanceSync.publish(context: context)
                    refresh()
                }
                return
            }
            switch id {
            case 10: pushPage?(.functions)
            case 49: pushPage?(.ghost)
            case 51: pushPage?(.deletedMessages)
            case 52:
                SidegramDisplayOption.moreChannelAdminTools.enabled.toggle()
                refresh()
            case 2000..<2022:
                let index = Int(id - 2000) / 2
                let option = sidegramMessageOptions[index].0
                option.enabled.toggle()
                refresh()
            case 2030:
                let picker = UINavigationController(rootViewController: SidegramDeletedOpacityPicker(onChange: refresh))
                picker.sheetPresentationController?.detents = [.medium()]
                context.sharedContext.mainWindow?.presentNative(picker)
            case 2031:
                SidegramDisplayOption.editMessagesLocally.enabled.toggle()
                refresh()
            case 2033:
                pushPage?(.messageArchive)
            case 2034:
                do {
                    let file = FileManager.default.temporaryDirectory.appendingPathComponent("Sidegram-Messages-\(UUID().uuidString).json")
                    let data = try JSONEncoder().encode(SidegramMessageArchive.entries(accountId: ghostAccountId))
                    try data.write(to: file, options: [.atomic, .completeFileProtection])
                    let share = UIActivityViewController(activityItems: [file], applicationActivities: nil)
                    share.completionWithItemsHandler = { _, _, _, _ in try? FileManager.default.removeItem(at: file) }
                    share.popoverPresentationController?.sourceView = share.view
                    context.sharedContext.mainWindow?.presentNative(share)
                } catch {
                    let alert = UIAlertController(title: "Не удалось экспортировать архив", message: error.localizedDescription, preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: presentation.strings.Common_OK, style: .default))
                    context.sharedContext.mainWindow?.presentNative(alert)
                }
            case 2036, 2037:
                let kind: SidegramMessageArchive.Kind = id == 2036 ? .deleted : .edited
                let alert = UIAlertController(title: "Очистить локальный архив?", message: "Сохранённые копии этого типа будут удалены.", preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: presentation.strings.Common_Cancel, style: .cancel))
                alert.addAction(UIAlertAction(title: "Очистить", style: .destructive, handler: { _ in
                    do {
                        try SidegramMessageArchive.clear(kind, accountId: ghostAccountId)
                        refresh()
                    } catch {
                        let errorAlert = UIAlertController(title: "Не удалось очистить архив", message: error.localizedDescription, preferredStyle: .alert)
                        errorAlert.addAction(UIAlertAction(title: presentation.strings.Common_OK, style: .default))
                        context.sharedContext.mainWindow?.presentNative(errorAlert)
                    }
                }))
                context.sharedContext.mainWindow?.presentNative(alert)
            case 2038:
                pushStorage?()
            case 400:
                SidegramGhostOption.enabled.set(!SidegramGhostOption.enabled.value(ghostAccountId), accountId: ghostAccountId)
                refresh()
            case 416, 417:
                let option: SidegramGhostOption = id == 416 ? .chatListButton : .homeScreenShortcut
                option.set(!option.value(ghostAccountId), accountId: ghostAccountId)
            case 403...407, 409...410:
                let index = Int(id - (id >= 409 ? 404 : 403))
                let option = ghostOptions[index].0
                option.set(!option.value(ghostAccountId), accountId: ghostAccountId)
                refresh()
            case 500... where screen == .ghost:
                let index = Int(id - 500)
                if ghostExceptions.indices.contains(index) {
                    SidegramGhostOption.setException(nil, title: "", peerId: ghostExceptions[index].key, accountId: ghostAccountId)
                    refresh()
                }
            case 60: pushPage?(.appearance)
            case 12: pushPage?(.avatarDecorations)
            case 45: pushPage?(.memberBackground)
            case 65: pushPage?(.replyBackground)
            case 63: pushPage?(.badge)
            case 47:
                defaults.removeObject(forKey: SidegramMemberNameplate.key(for: context))
                appearanceSync.publish(context: context)
                refresh()
            case 11: openGiftCustomizer()
            case 55:
                SidegramGiftFeature.manager.enabled.toggle()
                refresh()
            case 56:
                SidegramGiftFeature.presets.enabled.toggle()
                refresh()
            case 57:
                if SidegramGiftFeature.manager.enabled { openGiftManager?() }
            case 14:
                defaults.removeObject(forKey: decorationKey)
                NotificationCenter.default.post(name: SidegramAvatarDecoration.changed, object: nil)
                appearanceSync.publish(context: context)
                refresh()
            case 1200..<1300:
                let index = Int(id - 1200)
                guard SidegramAvatarDecoration.catalog.indices.contains(index) else { return }
                appearanceSync.withAppearanceSubscription(context: context) {
                    defaults.set(SidegramAvatarDecoration.catalog[index].id, forKey: decorationKey)
                    NotificationCenter.default.post(name: SidegramAvatarDecoration.changed, object: nil)
                    appearanceSync.publish(context: context)
                    refresh()
                }
            case 40:
                let peerId = context.account.peerId.toInt64()
                SidegramAvatarDecoration.setHidesInSavedMessages(!SidegramAvatarDecoration.hidesInSavedMessages(peerId: peerId), peerId: peerId)
                refresh()
            case 39:
                let peerId = context.account.peerId.toInt64()
                SidegramAvatarDecoration.setAnimationEnabled(!SidegramAvatarDecoration.animationEnabled(peerId: peerId), peerId: peerId)
                refresh()
            case 41, 42:
                let protection: SidegramFaceID = id == 41 ? .gift : .accountSwitch
                protection.setEnabled(!protection.isEnabled, completion: refresh)
            case 44:
                SidegramGiftSendingSettings.multipleGifts.toggle()
                refresh()
            case 50: openProfileCustomizer()
            case 61, 62:
                let key = id == 61 ? "Sidegram.HideChatsPremium" : "Sidegram.HideChatsTitle"
                defaults.set(!defaults.bool(forKey: key), forKey: key)
                NotificationCenter.default.post(name: Notification.Name("SidegramChatHeaderChanged"), object: nil)
                refresh()
            case 66:
                SidegramReplyBackground.standard.select(for: context)
                refresh()
            case 68:
                appearanceSync.withAppearanceSubscription(context: context) {
                    SidegramReplyBackground.nameplate.select(for: context)
                    refresh()
                }
            case 64: pushTabBar?()
            case 81:
                let peerId = context.account.peerId.toInt64()
                var appearance = LocalProfileAppearance.load(peerId: peerId)
                appearance.localPremiumEnabled = appearance.localPremiumEnabled != true
                LocalProfileAppearance.save(appearance, peerId: peerId)
                refresh()
            case 930:
                let key = "Sidegram.ArchiveNewPrivateChats"
                defaults.set(!defaults.bool(forKey: key), forKey: key)
                refresh()
            case 931:
                SidegramDisplayOption.reactionGlow.enabled.toggle()
                refresh()
            case 932:
                SidegramDisplayOption.hideEmptyChatGreeting.enabled.toggle()
                refresh()
            case 934 ... 937:
                defaults.set(Int(id - 934), forKey: "Sidegram.AnimationSpeed")
                refresh()
            case 78:
                SidegramDisplayOption.foldersAtBottom.enabled.toggle()
                refresh()
            case 82:
                SidegramDisplayOption.roleNameShimmer.enabled.toggle()
                refresh()
            case 83, 84:
                let role: SidegramRoleColor = id == 83 ? .admin : .owner
                let picker = UIColorPickerViewController()
                picker.supportsAlpha = false
                picker.selectedColor = UIColor(rgb: role.rgb)
                let delegate = SidegramRoleColorPickerDelegate(role: role, refresh: refresh)
                roleColorPickerDelegate = delegate
                picker.delegate = roleColorPickerDelegate
                context.sharedContext.mainWindow?.presentNative(picker)
            case 330...334:
                let options: [SidegramDisplayOption] = [.avatarProfileBackground, .sharpAvatarProfileBackground, .darkAvatarProfileBackground, .fullGiftBackground, .profileColorInSettings]
                options[Int(id - 330)].enabled.toggle()
                refresh()
            case 340...342:
                let detail = SidegramProfileDetail.allCases[Int(id - 340)]
                let alert = UIAlertController(title: detail.title, message: nil, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: detail == .registration ? "Под информацией" : "В информации профиля", style: .default) { _ in
                    detail.inMore = false
                    refresh()
                })
                alert.addAction(UIAlertAction(title: "В меню «Ещё»", style: .default) { _ in
                    detail.inMore = true
                    refresh()
                })
                alert.addAction(UIAlertAction(title: presentation.strings.Common_Cancel, style: .cancel))
                context.sharedContext.mainWindow?.presentNative(alert)
            case 919:
                let key = "Sidegram.DownloadTikTok"
                UserDefaults.standard.set(!UserDefaults.standard.bool(forKey: key), forKey: key)
                refresh()
            case 920, 921:
                let option: SidegramDisplayOption = id == 920 ? .profileMusicBubble : .compactPresence
                option.enabled.toggle()
                refresh()
            case 916, 917:
                SidegramDisplayOption.hideWalletBalanceAmount.enabled = id == 917
                refresh()
            case 335...338:
                let options: [SidegramDisplayOption] = [.fixInvisibleProfileName, .profileAvatarFade, .plainChatHeader, .fullChannelViews]
                options[Int(id - 335)].enabled.toggle()
                refresh()
            case 85:
                SidegramDisplayOption.hideProfileExtraLabels.enabled.toggle()
                refresh()
            case 73...77:
                let options: [SidegramDisplayOption] = [.registrationMonth, .messageSeconds, .disableCameraSwipe, .hideBusinessBot, .serviceTime]
                let option = options[Int(id - 73)]
                option.enabled.toggle()
                refresh()
            case 71:
                SidegramAvatarStatusSettings.showOnline.toggle()
                refresh()
            case 72:
                SidegramAvatarStatusSettings.showBlocked.toggle()
                refresh()
            case 201..<220:
                guard let style = SidegramBadgeStyle(rawValue: Int(id - 201)) else { return }
                defaults.set(style.rawValue, forKey: "Sidegram.HeaderBadge")
                context.sharedContext.mainWindow?.setAppBadgeImage(style.image())
                refresh()
            case 312:
                let alert = UIAlertController(title: "Ключевые слова рекламы", message: "Разделяй слова и фразы запятыми. Совпадения скрываются в каналах, когда включено скрытие рекламных постов.", preferredStyle: .alert)
                alert.addTextField { field in
                    field.text = SidegramVisibilityOption.advertisingKeywords.joined(separator: ", ")
                    field.clearButtonMode = .whileEditing
                }
                alert.addAction(UIAlertAction(title: presentation.strings.Common_Cancel, style: .cancel))
                alert.addAction(UIAlertAction(title: presentation.strings.Common_Save, style: .default, handler: { [weak alert] _ in
                    guard let text = alert?.textFields?.first?.text else { return }
                    var seen = Set<String>()
                    SidegramVisibilityOption.advertisingKeywords = text.split(whereSeparator: { $0 == "," || $0.isNewline })
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
                    refresh()
                }))
                context.sharedContext.mainWindow?.presentNative(alert)
            case 310...324:
                if let entry = sidegramVisibilityRows.first(where: { $0.id == id }) {
                    if entry.option == .profilePhones {
                        let previous = LocalProfileAppearance.load(peerId: context.account.peerId.toInt64()).hidePhoneNumber == true
                        entry.option.enabled = !SidegramVisibilityOption.hidesProfilePhone(previouslyHidden: previous)
                    } else {
                        entry.option.enabled.toggle()
                    }
                    refresh()
                }
            case 922:
                let peerId = context.account.peerId
                if SidegramListeningPresence.isEnabled(for: peerId) || appearanceSync.canPublish(peerId) {
                    SidegramListeningPresence.setEnabled(!SidegramListeningPresence.isEnabled(for: peerId), for: peerId)
                    refresh()
                    return
                }
                guard !appearanceLinkRequestInFlight else { return }
                let alert = UIAlertController(title: "Подтвердить аккаунт", message: "Подтверди аккаунт Telegram, чтобы публиковать текущий трек.", preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
                alert.addAction(UIAlertAction(title: "Подтвердить", style: .default) { _ in
                    appearanceLinkRequestInFlight = true
                    appearanceSync.confirmAccount(context: context) { success in
                        appearanceLinkRequestInFlight = false
                        if success {
                            SidegramListeningPresence.setEnabled(true, for: peerId)
                        } else {
                            let error = UIAlertController(title: "Не удалось подтвердить аккаунт", message: "Попробуй ещё раз позже.", preferredStyle: .alert)
                            error.addAction(UIAlertAction(title: "OK", style: .default))
                            context.sharedContext.mainWindow?.presentNative(error)
                        }
                        refresh()
                    }
                })
                context.sharedContext.mainWindow?.presentNative(alert)
            case 29611:
                guard !appearanceLinkRequestInFlight else { return }
                appearanceLinkRequestInFlight = true
                appearanceSync.confirmAccount(context: context) { success in
                    appearanceLinkRequestInFlight = false
                    refresh()
                    if !success {
                        let alert = UIAlertController(title: "Не удалось подтвердить аккаунт", message: "Попробуй ещё раз позже.", preferredStyle: .alert)
                        alert.addAction(UIAlertAction(title: "OK", style: .default))
                        context.sharedContext.mainWindow?.presentNative(alert)
                    }
                }
            case 29600:
                SidegramRecentActions.enabled.toggle()
                refresh()
            case 29601:
                openRecentActions?()
            case 29602:
                let alert = UIAlertController(title: "Очистить кэш недавних действий?", message: "Это удалит журнал всех чатов текущего аккаунта.", preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: presentation.strings.Common_Cancel, style: .cancel))
                alert.addAction(UIAlertAction(title: "Очистить", style: .destructive, handler: { _ in
                    SidegramRecentActions.clear(accountId: context.account.peerId) { error in
                        guard let error else { return }
                        DispatchQueue.main.async {
                            let errorAlert = UIAlertController(title: "Не удалось очистить журнал", message: error.localizedDescription, preferredStyle: .alert)
                            errorAlert.addAction(UIAlertAction(title: presentation.strings.Common_OK, style: .default))
                            context.sharedContext.mainWindow?.presentNative(errorAlert)
                        }
                    }
                }))
                context.sharedContext.mainWindow?.presentNative(alert)
            case 29501:
                updateMentionSettings { $0.isEnabled.toggle() }
            case 29502:
                if mentions.isEnabled { selectMentionException?() }
            case 30000..<Int32.max where screen == .functions:
                let index = Int(id - 30000)
                if mentions.isEnabled, mentionExceptions.indices.contains(index) {
                    let peerId = mentionExceptions[index].key
                    updateMentionSettings { $0.exceptions.removeValue(forKey: peerId) }
                }
            case 300: openChats()
            default: break
            }
        }
        let data = ItemListPresentationData(presentation)
        return (ItemListControllerState(presentationData: data, title: .text(screen.title), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentation.strings.Common_Back)),
                (ItemListNodeState(presentationData: data, entries: entries.sorted(), style: .blocks, animateChanges: true), (context, activate, ownPeer)))
    }
    let controller = ItemListController(context: context, state: signal)
    selectMentionException = { [weak controller] in
        let picker = context.sharedContext.makePeerSelectionController(PeerSelectionControllerParams(
            context: context,
            filter: [.excludeChannels, .excludeSecretChats, .excludeSavedMessages, .doNotSearchMessages, .excludeDisabled],
            hasContactSelector: false,
            title: "Исключение для упоминаний"
        ))
        picker.peerSelected = { [weak picker] peer, _ in
            switch peer {
            case .user, .legacyGroup:
                break
            case let .channel(channel):
                guard case .group = channel.info else { return }
            default:
                return
            }
            let presentation = context.sharedContext.currentPresentationData.with { $0 }
            let title = peer.displayTitle(strings: presentation.strings, displayOrder: presentation.nameDisplayOrder)
            updateMentionSettings { $0.exceptions[peer.id.toInt64()] = title }
            picker?.dismiss()
        }
        controller?.push(picker)
    }
    openRecentActions = { [weak controller] in
        controller?.push(sidegramRecentActionsController(context: context, peerId: nil))
    }
    openGiftManager = { [weak controller] in
        controller?.push(SidegramGiftManager(context: context))
    }
    pushPage = { [weak controller] page in
        controller?.push(makeSidegramSettingsController(context: context, screen: page, openGiftCustomizer: openGiftCustomizer, openProfileCustomizer: openProfileCustomizer, openChats: openChats, changes: changes))
    }
    pushTabBar = { [weak controller] in
        controller?.push(sidegramTabBarSettingsController(context: context))
    }
    pushStorage = { [weak controller] in
        controller?.push(context.sharedContext.makeStorageManagementController(context: context))
    }
    return controller
}

private func sidegramColorRow(presentationData: ItemListPresentationData, section: ItemListSectionId, title: String, rgb: UInt32, action: @escaping () -> Void) -> ListViewItem {
    let size = CGSize(width: 26, height: 26)
    let swatch = UIGraphicsImageRenderer(size: size).image { _ in
        UIColor(rgb: rgb).setFill()
        UIBezierPath(ovalIn: CGRect(origin: .zero, size: size)).fill()
    }.withRenderingMode(.alwaysOriginal)
    return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, icon: swatch, title: title, titleMaximumNumberOfLines: 0, label: String(format: "#%06X", rgb), sectionId: section, style: .blocks, disclosureStyle: .arrow, action: action)
}

private final class SidegramProfileSettingsArguments {
    let context: AccountContext
    let peerId: Int64
    let chooseBadgeEmoji: () -> Void
    let openPreview: (EnginePeer) -> Void
    let setBadgeStars: (Bool) -> Void
    let reset: () -> Void
    var setNameShimmer: (Bool) -> Void = { _ in }
    var editNameShimmerColor: (Bool) -> Void = { _ in }

    init(context: AccountContext, peerId: Int64, chooseBadgeEmoji: @escaping () -> Void, openPreview: @escaping (EnginePeer) -> Void, setBadgeStars: @escaping (Bool) -> Void, reset: @escaping () -> Void) {
        self.context = context
        self.peerId = peerId
        self.chooseBadgeEmoji = chooseBadgeEmoji
        self.openPreview = openPreview
        self.setBadgeStars = setBadgeStars
        self.reset = reset
    }
}

private enum SidegramProfileSettingsEntry: ItemListNodeEntry {
    case header(PresentationTheme, String)
    case preview(PresentationTheme, EnginePeer)
    case username(PresentationTheme, String)
    case phone(PresentationTheme, String)
    case badge(PresentationTheme, String)
    case badgeStars(PresentationTheme, Bool)
    case nameShimmer(PresentationTheme, Bool)
    case nameShimmerColor(PresentationTheme, Bool, UInt32)
    case fullProfileColor(PresentationTheme, Bool)
    case hidePostStory(PresentationTheme, Bool)
    case accountDetails(PresentationTheme, String, String)
    case showAccountId(PresentationTheme, Bool)
    case showDatacenter(PresentationTheme, Bool)
    case info(PresentationTheme, String)
    case reset(PresentationTheme)

    var section: ItemListSectionId {
        switch self {
        case .header, .preview, .accountDetails, .username:
            return 0
        case .phone:
            return 1
        case .badge, .badgeStars, .nameShimmer, .nameShimmerColor, .fullProfileColor, .hidePostStory, .showAccountId, .showDatacenter, .info, .reset:
            return 2
        }
    }

    var stableId: Int32 {
        switch self {
        case .header: return 0
        case .preview: return -2
        case .accountDetails: return -1
        case .username: return 1
        case .phone: return 2
        case .badge: return 3
        case .badgeStars: return 4
        case .fullProfileColor: return 5
        case .hidePostStory: return 6
        case .showAccountId: return 7
        case .showDatacenter: return 8
        case .info: return 9
        case .reset: return 10
        case .nameShimmer: return 11
        case let .nameShimmerColor(_, isStart, _): return isStart ? 12 : 13
        }
    }

    static func ==(lhs: SidegramProfileSettingsEntry, rhs: SidegramProfileSettingsEntry) -> Bool {
        switch lhs {
        case let .header(lhsTheme, lhsText):
            if case let .header(rhsTheme, rhsText) = rhs { return lhsTheme === rhsTheme && lhsText == rhsText }
        case let .preview(theme, peer):
            if case let .preview(otherTheme, otherPeer) = rhs {
                return theme === otherTheme && peer == otherPeer
            }
        case let .username(lhsTheme, lhsText):
            if case let .username(rhsTheme, rhsText) = rhs { return lhsTheme === rhsTheme && lhsText == rhsText }
        case let .phone(theme, value):
            if case let .phone(otherTheme, otherValue) = rhs { return theme === otherTheme && value == otherValue }
        case let .badge(theme, value):
            if case let .badge(otherTheme, otherValue) = rhs { return theme === otherTheme && value == otherValue }
        case let .nameShimmer(theme, value):
            if case let .nameShimmer(otherTheme, otherValue) = rhs { return theme === otherTheme && value == otherValue }
        case let .nameShimmerColor(theme, isStart, rgb):
            if case let .nameShimmerColor(otherTheme, otherIsStart, otherRGB) = rhs { return theme === otherTheme && isStart == otherIsStart && rgb == otherRGB }
        case let .badgeStars(theme, value):
            if case let .badgeStars(otherTheme, otherValue) = rhs { return theme === otherTheme && value == otherValue }
        case let .fullProfileColor(theme, value):
            if case let .fullProfileColor(otherTheme, otherValue) = rhs { return theme === otherTheme && value == otherValue }
        case let .hidePostStory(theme, value):
            if case let .hidePostStory(otherTheme, otherValue) = rhs { return theme === otherTheme && value == otherValue }
        case let .showAccountId(theme, value):
            if case let .showAccountId(otherTheme, otherValue) = rhs { return theme === otherTheme && value == otherValue }
        case let .showDatacenter(theme, value):
            if case let .showDatacenter(otherTheme, otherValue) = rhs { return theme === otherTheme && value == otherValue }
        case let .info(theme, value):
            if case let .info(otherTheme, otherValue) = rhs { return theme === otherTheme && value == otherValue }
        case let .accountDetails(theme, id, datacenter):
            if case let .accountDetails(otherTheme, otherId, otherDatacenter) = rhs {
                return theme === otherTheme && id == otherId && datacenter == otherDatacenter
            }
        case let .reset(theme):
            if case let .reset(otherTheme) = rhs { return theme === otherTheme }
        }
        return false
    }

    static func < (lhs: SidegramProfileSettingsEntry, rhs: SidegramProfileSettingsEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! SidegramProfileSettingsArguments
        switch self {
        case let .header(_, text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .preview(_, peer):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, context: arguments.context, iconPeer: peer, showOwnPeerAvatar: true, title: "Предпросмотр профиля", titleMaximumNumberOfLines: 0, label: "", sectionId: self.section, style: .blocks, disclosureStyle: .arrow, action: {
                arguments.openPreview(peer)
            })
        case let .username(_, value):
            return ItemListSingleLineInputItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: NSAttributedString(string: "Юзернейм", textColor: presentationData.theme.list.itemPrimaryTextColor),
                text: value,
                placeholder: "например, sidegram_user",
                type: .regular(capitalization: false, autocorrection: false),
                spacing: 16.0,
                sectionId: self.section,
                textUpdated: { text in
                    var updated = LocalProfileAppearance.load(peerId: arguments.peerId)
                    let username = text.trimmingCharacters(in: CharacterSet(charactersIn: "@ ").union(.whitespacesAndNewlines))
                    updated.username = username.isEmpty ? nil : username
                    LocalProfileAppearance.save(updated, peerId: arguments.peerId)
                },
                action: {}
            )
        case let .phone(_, value):
            return ItemListSingleLineInputItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: NSAttributedString(string: "Номер телефона", textColor: presentationData.theme.list.itemPrimaryTextColor),
                text: value,
                placeholder: "+1 555 123 4567",
                type: .regular(capitalization: false, autocorrection: false),
                spacing: 16.0,
                sectionId: self.section,
                textUpdated: { text in
                    var updated = LocalProfileAppearance.load(peerId: arguments.peerId)
                    let phoneNumber = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    updated.phoneNumber = phoneNumber.isEmpty ? nil : phoneNumber
                    LocalProfileAppearance.save(updated, peerId: arguments.peerId)
                },
                action: {}
            )
        case let .badge(_, label):
            return ItemListDisclosureItem(
                presentationData: presentationData,
                systemStyle: .glass,
                icon: sidegramSettingsIcon("Badge", theme: presentationData.theme),
                title: "Значок рядом с именем",
                label: label,
                labelStyle: .detailText,
                sectionId: self.section,
                style: .blocks,
                action: arguments.chooseBadgeEmoji
            )
        case let .badgeStars(_, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, icon: sidegramSettingsIcon("Stars", theme: presentationData.theme), title: "Звёзды за значком", value: value, enabled: true, maximumNumberOfLines: 0, sectionId: self.section, style: .blocks, updated: arguments.setBadgeStars)
        case let .fullProfileColor(_, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, icon: generateTintedImage(image: UIImage(systemName: "paintpalette"), color: presentationData.theme.overallDarkAppearance ? .white : .black), title: "Цвет на весь профиль", value: value, enabled: true, maximumNumberOfLines: 0, sectionId: self.section, style: .blocks, updated: { enabled in
                var appearance = LocalProfileAppearance.load(peerId: arguments.peerId)
                appearance.fullProfileColorEnabled = enabled
                LocalProfileAppearance.save(appearance, peerId: arguments.peerId)
            })
        case let .nameShimmer(_, enabled):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: "Перелив ника", value: enabled, sectionId: self.section, style: .blocks, updated: arguments.setNameShimmer)
        case let .nameShimmerColor(_, isStart, rgb):
            return sidegramColorRow(presentationData: presentationData, section: self.section, title: isStart ? "Основной цвет ника" : "Цвет градиента", rgb: rgb, action: {
                arguments.editNameShimmerColor(isStart)
            })
        case let .accountDetails(_, id, datacenter):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: id, titleMaximumNumberOfLines: 0, label: datacenter, sectionId: self.section, style: .blocks, disclosureStyle: .none, action: nil)
        case let .hidePostStory(_, enabled):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: "Скрыть кнопку «Выложить историю»", value: enabled, enabled: true, maximumNumberOfLines: 0, sectionId: self.section, style: .blocks, updated: { value in
                var appearance = LocalProfileAppearance.load(peerId: arguments.peerId)
                appearance.hidePostStoryButton = value
                LocalProfileAppearance.save(appearance, peerId: arguments.peerId)
            })
        case let .showAccountId(_, enabled):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: "Показывать ID аккаунта", value: enabled, enabled: true, maximumNumberOfLines: 0, sectionId: self.section, style: .blocks, updated: { value in
                var appearance = LocalProfileAppearance.load(peerId: arguments.peerId)
                appearance.showAccountId = value
                LocalProfileAppearance.save(appearance, peerId: arguments.peerId)
            })
        case let .showDatacenter(_, enabled):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: "Показывать дата-центр", value: enabled, enabled: true, maximumNumberOfLines: 0, sectionId: self.section, style: .blocks, updated: { value in
                var appearance = LocalProfileAppearance.load(peerId: arguments.peerId)
                appearance.showDatacenter = value
                LocalProfileAppearance.save(appearance, peerId: arguments.peerId)
            })
        case let .info(_, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case .reset:
            return ItemListActionItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: "Сбросить оформление профиля",
                kind: .destructive,
                alignment: .natural,
                sectionId: self.section,
                style: .blocks,
                action: arguments.reset
            )
        }
    }
}

public func sidegramProfileSettingsController(context: AccountContext, chooseBadgeEmoji: @escaping () -> Void) -> ViewController {
    let peerId = context.account.peerId.toInt64()
    let initial = LocalProfileAppearance.load(peerId: peerId)
    let badgeStars = ValuePromise(initial.badgeStarsEnabled ?? true, ignoreRepeated: true)
    var openPreview: ((EnginePeer) -> Void)?
    let arguments = SidegramProfileSettingsArguments(context: context, peerId: peerId, chooseBadgeEmoji: chooseBadgeEmoji, openPreview: { peer in
        openPreview?(peer)
    }, setBadgeStars: { enabled in
        var updated = LocalProfileAppearance.load(peerId: peerId)
        updated.badgeStarsEnabled = enabled
        LocalProfileAppearance.save(updated, peerId: peerId)
        SidegramAppearanceSync.shared.publish(context: context)
        badgeStars.set(LocalProfileAppearance.load(peerId: peerId).badgeStarsEnabled ?? true)
    }, reset: {
        LocalProfileAppearance.save(LocalProfileAppearance(username: nil, phoneNumber: nil, badgeEmojiFileId: nil), peerId: peerId)
        SidegramAppearanceSync.shared.publish(context: context)
        badgeStars.set(LocalProfileAppearance.load(peerId: peerId).badgeStarsEnabled ?? true)
    })
    var nameColorPickerDelegate: SidegramRoleColorPickerDelegate?
    let defaultNameColors = SidegramProfilePalette(inner: 0xf918a3, outer: 0xffc448)
    let lastNameColorsKey = "Sidegram.LastNameShimmerColors.\(peerId)"
    arguments.setNameShimmer = { enabled in
        if enabled {
            SidegramAppearanceSync.shared.withAppearanceSubscription(context: context) {
                let previous = UserDefaults.standard.data(forKey: lastNameColorsKey).flatMap {
                    try? JSONDecoder().decode(SidegramProfilePalette.self, from: $0)
                }
                SidegramAppearanceSync.saveNameColors(previous ?? defaultNameColors, context: context)
            }
        } else {
            if let colors = SidegramAppearanceSync.localNameColors(peerId: context.account.peerId),
               let encoded = try? JSONEncoder().encode(colors) {
                UserDefaults.standard.set(encoded, forKey: lastNameColorsKey)
            }
            SidegramAppearanceSync.saveNameColors(nil, context: context)
        }
    }
    arguments.editNameShimmerColor = { isStart in
        SidegramAppearanceSync.shared.withAppearanceSubscription(context: context) {
            guard let colors = SidegramAppearanceSync.localNameColors(peerId: context.account.peerId) else { return }
            let picker = UIColorPickerViewController()
            picker.supportsAlpha = false
            picker.selectedColor = UIColor(rgb: isStart ? colors.inner : colors.outer)
            let delegate = SidegramRoleColorPickerDelegate { rgb in
                guard let current = SidegramAppearanceSync.localNameColors(peerId: context.account.peerId) else { return }
                let updated = SidegramProfilePalette(inner: isStart ? rgb : current.inner, outer: isStart ? current.outer : rgb)
                if current != updated {
                    SidegramAppearanceSync.saveNameColors(updated, context: context)
                }
            }
            nameColorPickerDelegate = delegate
            picker.delegate = nameColorPickerDelegate
            context.sharedContext.mainWindow?.presentNative(picker)
        }
    }
    let updates = Signal<Void, NoError> { subscriber in
        let token = NotificationCenter.default.addObserver(forName: LocalProfileAppearance.changed, object: nil, queue: .main) { _ in
            subscriber.putNext(())
        }
        let colorsToken = NotificationCenter.default.addObserver(forName: SidegramAppearanceSync.nameColorsChanged, object: nil, queue: .main) { _ in
            subscriber.putNext(())
        }
        subscriber.putNext(())
        return ActionDisposable {
            NotificationCenter.default.removeObserver(token)
            NotificationCenter.default.removeObserver(colorsToken)
        }
    }
    let peer = context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.Peer(id: context.account.peerId))
    let signal = combineLatest(context.sharedContext.presentationData, badgeStars.get(), peer, updates)
    |> deliverOnMainQueue
    |> map { presentationData, badgeStarsEnabled, ownPeer, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let badgeLabel = "Выбрать или заменить премиум-эмодзи"
        let appearance = LocalProfileAppearance.load(peerId: peerId)
        let hidesPhone = SidegramVisibilityOption.hidesProfilePhone(previouslyHidden: appearance.hidePhoneNumber == true)
        let nameColors = SidegramAppearanceSync.localNameColors(peerId: context.account.peerId)
        var entries: [SidegramProfileSettingsEntry] = [
            .header(presentationData.theme, "ОТОБРАЖЕНИЕ В SIDEGRAM"),
            .username(presentationData.theme, initial.username ?? ""),
            .badge(presentationData.theme, badgeLabel),
            .badgeStars(presentationData.theme, badgeStarsEnabled),
            .nameShimmer(presentationData.theme, nameColors != nil),
            .fullProfileColor(presentationData.theme, appearance.fullProfileColorEnabled ?? false),
            .hidePostStory(presentationData.theme, appearance.hidePostStoryButton ?? false),
            .showAccountId(presentationData.theme, appearance.showAccountId ?? false),
            .showDatacenter(presentationData.theme, appearance.showDatacenter ?? false),
            .info(presentationData.theme, "Эти поля меняют только локальное отображение профиля. Настоящие имя пользователя и номер аккаунта Telegram остаются прежними."),
            .reset(presentationData.theme)
        ]
        if let nameColors {
            entries.append(.nameShimmerColor(presentationData.theme, true, nameColors.inner))
            entries.append(.nameShimmerColor(presentationData.theme, false, nameColors.outer))
        }
        if let ownPeer {
            entries.append(.preview(presentationData.theme, ownPeer))
        }
        if !hidesPhone {
            entries.append(.phone(presentationData.theme, appearance.phoneNumber ?? ""))
        }
        if let details = appearance.accountDetails(context: context) {
            entries.insert(.accountDetails(presentationData.theme, details.id, details.datacenter), at: 1)
        }
        let controllerState = ItemListControllerState(
            presentationData: ItemListPresentationData(presentationData),
            title: .text("Профиль Sidegram"),
            leftNavigationButton: nil,
            rightNavigationButton: nil,
            backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back)
        )
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries.sorted(), style: .blocks, animateChanges: false)
        return (controllerState, (listState, arguments))
    }
    let controller = ItemListController(context: context, state: signal)
    openPreview = { [weak controller] peer in
        if let profile = context.sharedContext.makePeerInfoController(context: context, updatedPresentationData: nil, peer: peer, mode: .myProfile, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil) {
            controller?.push(profile)
        }
    }
    return controller
}

private struct SidegramChatMediaEntry: ItemListNodeEntry {
    let stableId: Int32
    let theme: PresentationTheme
    let title: String
    let value: Bool
    var section: ItemListSectionId { 0 }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.stableId == rhs.stableId && lhs.theme === rhs.theme && lhs.title == rhs.title && lhs.value == rhs.value
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let action = arguments as! (Int32, Bool) -> Void
        switch self.stableId {
        case 0, 7:
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: self.title, titleMaximumNumberOfLines: 0, label: "", sectionId: self.section, style: .blocks, action: { action(self.stableId, true) })
        case 3:
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: self.title, titleMaximumNumberOfLines: 0, label: self.value ? "Задняя" : "Передняя", sectionId: self.section, style: .blocks, disclosureStyle: .optionArrows, action: { action(self.stableId, !self.value) })
        case 4:
            return ItemListTextItem(presentationData: presentationData, text: .plain(self.title), sectionId: self.section)
        default:
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: self.title, value: self.value, enabled: true, maximumNumberOfLines: 0, sectionId: self.section, style: .blocks, updated: { action(self.stableId, $0) })
        }
    }
}

func sidegramChatMediaController(context: AccountContext) -> ViewController {
    return sidegramChatMediaList(context: context, title: "Медиа", openMedia: nil)
}

private func sidegramChatMediaList(context: AccountContext, title: String, openMedia: (() -> Void)?) -> ViewController {
    let changes = ValuePromise<Int>(0)
    var revision = 0
    var openMusic: (() -> Void)?
    let action: (Int32, Bool) -> Void = { id, value in
        switch id {
        case 0:
            openMedia?()
            return
        case 1:
            SidegramChatMediaSettings.hideGalleryCamera = value
        case 2:
            SidegramChatMediaSettings.sendVideosAsCircles = value
        case 3:
            SidegramChatMediaSettings.useRearCircleCamera = value
        case 5:
            SidegramChatAppearanceSettings.editMessagePriceWithKeyboard = value
        case 6:
            SidegramDisplayOption.revealMediaSpoilers.enabled = value
        case 7:
            openMusic?()
            return
        default:
            return
        }
        revision += 1
        changes.set(revision)
    }
    let signal = combineLatest(context.sharedContext.presentationData, changes.get())
    |> deliverOnMainQueue
    |> map { presentationData, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let theme = presentationData.theme
        let data = ItemListPresentationData(presentationData)
        let entries: [SidegramChatMediaEntry]
        if openMedia != nil {
            entries = [SidegramChatMediaEntry(stableId: 0, theme: theme, title: "Медиа", value: false)]
        } else {
            entries = [
                SidegramChatMediaEntry(stableId: 1, theme: theme, title: "Убрать камеру из галереи", value: SidegramChatMediaSettings.hideGalleryCamera),
                SidegramChatMediaEntry(stableId: 2, theme: theme, title: "Показывать «Отправить кружком»", value: SidegramChatMediaSettings.sendVideosAsCircles),
                SidegramChatMediaEntry(stableId: 3, theme: theme, title: "Камера для кружков", value: SidegramChatMediaSettings.useRearCircleCamera),
                SidegramChatMediaEntry(stableId: 4, theme: theme, title: "В меню «⋯» появится «Отправить кружком» для одного видео до 60 секунд без правок и подписи. Нажми на строку «Камера для кружков», чтобы сменить камеру.", value: false),
                SidegramChatMediaEntry(stableId: 5, theme: theme, title: "Ввод цены сообщения с клавиатуры", value: SidegramChatAppearanceSettings.editMessagePriceWithKeyboard),
                SidegramChatMediaEntry(stableId: 6, theme: theme, title: "Убирать спойлер с фото и видео", value: SidegramDisplayOption.revealMediaSpoilers.enabled),
                SidegramChatMediaEntry(stableId: 7, theme: theme, title: "Настройки музыки", value: false)
            ]
        }
        return (
            ItemListControllerState(presentationData: data, title: .text(title), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back)),
            (ItemListNodeState(presentationData: data, entries: entries, style: .blocks, animateChanges: false), action)
        )
    }
    let controller = ItemListController(context: context, state: signal)
    openMusic = { [weak controller] in controller?.push(sidegramMusicSettingsController(context: context)) }
    return controller
}

public enum SidegramBadgeStyle: Int, CaseIterable {
    case hidden, white, graphite, outline, cream, blue, midnight, mint, violet

    public static var selected: Self {
        return Self(rawValue: UserDefaults.standard.object(forKey: "Sidegram.HeaderBadge") as? Int ?? Self.blue.rawValue) ?? .blue
    }

    var title: String {
        switch self {
        case .hidden: return "Скрыть"
        case .white: return "Белый"
        case .graphite: return "Графит"
        case .outline: return "Контур"
        case .cream: return "Кремовый"
        case .blue: return "Синий"
        case .midnight: return "Полночь"
        case .mint: return "Мята"
        case .violet: return "Фиолет"
        }
    }

    public func image() -> UIImage? {
        guard self != .hidden else { return nil }
        let size = CGSize(width: 116.0, height: 29.0)
        let palette: (UInt32, UInt32)
        switch self {
        case .hidden, .outline: palette = (0x191B20, 0x191B20)
        case .white: palette = (0xFFFFFF, 0xF5F5F5)
        case .graphite: palette = (0x373840, 0x202126)
        case .cream: palette = (0xFFF9E6, 0xEFE0BF)
        case .blue: palette = (0x148CD0, 0x185BDA)
        case .midnight: palette = (0x162E61, 0x080E27)
        case .mint: palette = (0xC5F5E7, 0x69D0B8)
        case .violet: palette = (0x5D2FBC, 0x70268B)
        }
        let ink: UIColor = self == .white || self == .cream || self == .mint ? .black : .white
        return UIGraphicsImageRenderer(size: size).image { renderer in
            let bounds = CGRect(origin: .zero, size: size)
            let capsule = UIBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), cornerRadius: size.height * 0.5)
            let cg = renderer.cgContext
            cg.saveGState()
            capsule.addClip()
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(rgb: palette.0).cgColor, UIColor(rgb: palette.1).cgColor] as CFArray, locations: nil) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }
            if self == .midnight {
                UIColor.white.withAlphaComponent(0.45).setFill()
                for point in [CGPoint(x: 6, y: 7), CGPoint(x: 29, y: 23), CGPoint(x: 106, y: 7), CGPoint(x: 97, y: 24)] {
                    cg.fillEllipse(in: CGRect(origin: point, size: CGSize(width: 1.4, height: 1.4)))
                }
            }
            cg.restoreGState()
            if self == .outline {
                UIColor.white.setStroke()
                capsule.stroke()
            }
            generateTintedImage(image: UIImage(bundleImageName: "Settings/SidegramMenu"), color: ink)?.draw(in: CGRect(x: 12, y: 6, width: 17, height: 17))
            let title = NSAttributedString(string: "SIDEGRAM", attributes: [.font: UIFont.systemFont(ofSize: 13, weight: .heavy), .foregroundColor: ink])
            title.draw(at: CGPoint(x: 36, y: floor((size.height - title.size().height) * 0.5)))
        }
    }
}
