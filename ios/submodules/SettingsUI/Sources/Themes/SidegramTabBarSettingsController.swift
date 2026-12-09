import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramUIPreferences
import TelegramPresentationData
import AccountContext
import AppBundle
import ComponentFlow
import TabBarComponent
import NewsFeedSupport

func sidegramTabBarSettingsTitle(_ strings: PresentationStrings) -> String {
    return strings.baseLanguageCode.lowercased().hasPrefix("ru") ? "Нижняя панель" : "Tab Bar"
}

public func sidegramTabBarSettingsController(context: AccountContext) -> ViewController {
    return SidegramTabBarSettingsController(context: context)
}

final class SidegramTabBarSettingsController: ViewController {
    private enum Tab: String, CaseIterable {
        case calls
        case news
        case chats
        case settings
    }

    private let context: AccountContext
    private let presentationData: PresentationData
    private let russian: Bool
    private var appearance = SidegramTabBarAppearance.load()
    private var showCalls = CallListSettings.defaultSettings.showTab
    private var showNews = false
    private var selectedTab: Tab = .settings
    private var tabItems: [Tab: UITabBarItem] = [:]
    private let disposables = DisposableSet()

    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let previewContainer = UIView()
    private let preview = ComponentView<Empty>()
    private let callsSwitch = UISwitch()
    private let newsSwitch = UISwitch()
    private let chatsSwitch = UISwitch()
    private let titlesSwitch = UISwitch()
    private let widthSwitch = UISwitch()
    private let heightSwitch = UISwitch()
    private let widthSlider = UISlider()
    private let heightSlider = UISlider()
    private let widthValue = UILabel()
    private let heightValue = UILabel()
    private var widthRow: UIView?
    private var heightRow: UIView?

    init(context: AccountContext) {
        self.context = context
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.presentationData = presentationData
        self.russian = presentationData.strings.baseLanguageCode.lowercased().hasPrefix("ru")
        self.showNews = isNewsFeedEnabled(appConfiguration: context.currentAppConfiguration.with { $0 })
        super.init(navigationBarPresentationData: NavigationBarPresentationData(presentationData: presentationData))
        self.title = sidegramTabBarSettingsTitle(presentationData.strings)
        self.statusBar.statusBarStyle = presentationData.theme.rootController.statusBarStyle.style
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.disposables.dispose()
    }

    override func loadDisplayNode() {
        self.displayNode = ASDisplayNode()
        self.displayNodeDidLoad()

        let theme = self.presentationData.theme
        self.view.backgroundColor = theme.list.blocksBackgroundColor
        self.view.addSubview(self.scrollView)
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.scrollView.alwaysBounceVertical = true
        self.scrollView.addSubview(self.stack)
        self.stack.translatesAutoresizingMaskIntoConstraints = false
        self.stack.axis = .vertical
        self.stack.spacing = 12.0
        NSLayoutConstraint.activate([
            self.stack.topAnchor.constraint(equalTo: self.scrollView.contentLayoutGuide.topAnchor, constant: 16),
            self.stack.bottomAnchor.constraint(equalTo: self.scrollView.contentLayoutGuide.bottomAnchor, constant: -20),
            self.stack.leadingAnchor.constraint(equalTo: self.scrollView.contentLayoutGuide.leadingAnchor, constant: 16),
            self.stack.trailingAnchor.constraint(equalTo: self.scrollView.contentLayoutGuide.trailingAnchor, constant: -16),
            self.stack.widthAnchor.constraint(equalTo: self.scrollView.frameLayoutGuide.widthAnchor, constant: -32)
        ])

        let previewTitle = self.makeLabel(self.localized("Предпросмотр", "Preview"), secondary: true)
        previewTitle.accessibilityTraits.insert(.header)
        self.stack.addArrangedSubview(previewTitle)
        self.previewContainer.backgroundColor = theme.list.itemBlocksBackgroundColor
        self.previewContainer.layer.cornerRadius = 20
        self.previewContainer.heightAnchor.constraint(equalToConstant: 110).isActive = true
        self.stack.addArrangedSubview(self.previewContainer)

        let visibility = self.makeGroup()
        visibility.addArrangedSubview(self.makeSwitchRow(self.localized("Скрыть звонки", "Hide Calls"), self.callsSwitch, action: #selector(self.togglesChanged)))
        visibility.addArrangedSubview(self.makeSwitchRow(self.localized("Скрыть чаты", "Hide Chats"), self.chatsSwitch, action: #selector(self.togglesChanged)))
        visibility.addArrangedSubview(self.makeSwitchRow(self.localized("Скрыть новости", "Hide News"), self.newsSwitch, action: #selector(self.togglesChanged)))
        visibility.addArrangedSubview(self.makeSwitchRow(self.localized("Скрыть названия вкладок", "Hide Tab Labels"), self.titlesSwitch, action: #selector(self.togglesChanged)))

        let dimensions = self.makeGroup()
        dimensions.addArrangedSubview(self.makeSwitchRow(self.localized("Своя ширина вкладок", "Custom Tab Width"), self.widthSwitch, action: #selector(self.togglesChanged)))
        let widthRow = self.makeSliderRow(self.widthSlider, value: self.widthValue, range: SidegramTabBarAppearance.widths, name: self.localized("Ширина вкладок", "Tab Width"))
        self.widthRow = widthRow
        dimensions.addArrangedSubview(widthRow)
        dimensions.addArrangedSubview(self.makeSwitchRow(self.localized("Своя высота вкладок", "Custom Tab Height"), self.heightSwitch, action: #selector(self.togglesChanged)))
        let heightRow = self.makeSliderRow(self.heightSlider, value: self.heightValue, range: SidegramTabBarAppearance.heights, name: self.localized("Высота вкладок", "Tab Height"))
        self.heightRow = heightRow
        dimensions.addArrangedSubview(heightRow)

        let note = self.makeLabel(self.localized(
            "Размеры применяются к нижней панели. Вкладка «Настройки» всегда доступна.",
            "Sizes apply to the bottom bar. The Settings tab is always available."
        ), secondary: true)
        self.stack.addArrangedSubview(note)

        let strings = self.presentationData.strings
        self.makeTab(.calls, title: strings.Calls_TabTitle, image: "IconCalls", fallback: "phone.fill")
        self.makeTab(.news, title: strings.News_Title, image: "IconNews", fallback: "newspaper")
        self.makeTab(.chats, title: strings.DialogList_Title, image: "IconChats", fallback: "bubble.left.and.bubble.right.fill")
        self.makeTab(.settings, title: strings.Settings_Title, image: "IconSettings", fallback: "gearshape.fill")

        self.updateControls()
        self.disposables.add((self.context.sharedContext.accountManager.sharedData(keys: [ApplicationSpecificSharedDataKeys.callListSettings])
        |> deliverOnMainQueue).start(next: { [weak self] data in
            guard let self else {
                return
            }
            self.showCalls = (data.entries[ApplicationSpecificSharedDataKeys.callListSettings]?.get(CallListSettings.self) ?? .defaultSettings).showTab
            self.updateControls()
            self.updatePreview()
        }))
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        let top = self.navigationLayout(layout: layout).navigationFrame.maxY
        let insets = layout.insets(options: [])
        let width = min(600, max(0, layout.size.width - layout.safeInsets.left - layout.safeInsets.right))
        transition.updateFrame(view: self.scrollView, frame: CGRect(
            x: layout.safeInsets.left + (layout.size.width - layout.safeInsets.left - layout.safeInsets.right - width) / 2,
            y: top,
            width: width,
            height: max(0, layout.size.height - top - insets.bottom)
        ))
        self.scrollView.layoutIfNeeded()
        self.updatePreview()
    }

    private func localized(_ ru: String, _ en: String) -> String {
        return self.russian ? ru : en
    }

    private func makeLabel(_ title: String, secondary: Bool = false) -> UILabel {
        let label = UILabel()
        label.text = title
        label.textColor = secondary ? self.presentationData.theme.list.itemSecondaryTextColor : self.presentationData.theme.list.itemPrimaryTextColor
        label.font = UIFont.preferredFont(forTextStyle: secondary ? .footnote : .body)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        return label
    }

    private func makeGroup() -> UIStackView {
        let group = UIStackView()
        group.axis = .vertical
        group.backgroundColor = self.presentationData.theme.list.itemBlocksBackgroundColor
        group.layer.cornerRadius = 20
        self.stack.addArrangedSubview(group)
        return group
    }

    private func makeSwitchRow(_ title: String, _ control: UISwitch, action: Selector) -> UIView {
        let row = UIStackView(arrangedSubviews: [self.makeLabel(title), control])
        row.spacing = 12
        row.alignment = .center
        row.isLayoutMarginsRelativeArrangement = true
        row.layoutMargins = UIEdgeInsets(top: 7, left: 16, bottom: 7, right: 16)
        control.setContentHuggingPriority(.required, for: .horizontal)
        control.setContentCompressionResistancePriority(.required, for: .horizontal)
        control.onTintColor = self.presentationData.theme.list.itemSwitchColors.positiveColor
        control.accessibilityLabel = title
        control.addTarget(self, action: action, for: .valueChanged)
        return row
    }

    private func makeSliderRow(_ slider: UISlider, value: UILabel, range: ClosedRange<Int>, name: String) -> UIView {
        slider.minimumValue = Float(range.lowerBound)
        slider.maximumValue = Float(range.upperBound)
        slider.minimumTrackTintColor = self.presentationData.theme.list.itemAccentColor
        slider.accessibilityLabel = name
        slider.addTarget(self, action: #selector(self.slidersChanged), for: .valueChanged)
        value.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        value.textColor = self.presentationData.theme.list.itemSecondaryTextColor
        value.textAlignment = .right
        value.setContentHuggingPriority(.required, for: .horizontal)
        value.setContentCompressionResistancePriority(.required, for: .horizontal)
        value.isAccessibilityElement = false
        let row = UIStackView(arrangedSubviews: [slider, value])
        row.spacing = 12
        row.alignment = .center
        row.isLayoutMarginsRelativeArrangement = true
        row.layoutMargins = UIEdgeInsets(top: 5, left: 16, bottom: 10, right: 16)
        return row
    }

    private func makeTab(_ tab: Tab, title: String, image: String, fallback: String) {
        let icon = (UIImage(bundleImageName: "Chat List/Tabs/\(image)") ?? UIImage(systemName: fallback))?.withRenderingMode(.alwaysTemplate)
        self.tabItems[tab] = UITabBarItem(title: title, image: icon, selectedImage: icon)
    }

    private func updateControls() {
        self.callsSwitch.isOn = !self.showCalls
        self.newsSwitch.isOn = self.appearance.hideNews
        self.newsSwitch.isEnabled = self.showNews
        self.chatsSwitch.isOn = self.appearance.hideChats
        self.titlesSwitch.isOn = self.appearance.hideTitles
        self.widthSwitch.isOn = self.appearance.usesCustomWidth
        self.heightSwitch.isOn = self.appearance.usesCustomHeight
        self.widthRow?.isHidden = !self.appearance.usesCustomWidth
        self.heightRow?.isHidden = !self.appearance.usesCustomHeight
        self.widthSlider.setValue(Float(self.appearance.width), animated: false)
        self.heightSlider.setValue(Float(self.appearance.height), animated: false)
        self.updateDimensionLabels()
    }

    private func updateDimensionLabels() {
        self.widthValue.text = "\(self.appearance.width) pt"
        self.heightValue.text = "\(self.appearance.height) pt"
        self.widthSlider.accessibilityValue = self.widthValue.text
        self.heightSlider.accessibilityValue = self.heightValue.text
    }

    private func updatePreview() {
        let availableWidth = self.previewContainer.bounds.width
        guard availableWidth > 32 else {
            return
        }
        let tabs = Tab.allCases.filter { tab in
            switch tab {
            case .calls: return self.showCalls
            case .news: return self.showNews && !self.appearance.hideNews
            case .chats: return !self.appearance.hideChats
            case .settings: return true
            }
        }
        if !tabs.contains(self.selectedTab) {
            self.selectedTab = tabs.contains(.chats) ? .chats : .settings
        }

        let items = tabs.compactMap { tab -> TabBarComponent.Item? in
            guard let item = self.tabItems[tab] else {
                return nil
            }
            return TabBarComponent.Item(content: .tabBarItem(item), action: { [weak self] _ in
                self?.selectedTab = tab
                self?.updatePreview()
            }, doubleTapAction: nil, contextAction: nil)
        }
        let selectedId = self.tabItems[self.selectedTab].map { AnyHashable(ObjectIdentifier($0)) }
        let size = self.preview.update(
            transition: .immediate,
            component: AnyComponent(TabBarComponent(
                theme: self.presentationData.theme,
                strings: self.presentationData.strings,
                items: items,
                search: nil,
                selectedId: selectedId,
                outerInsets: .zero,
                axis: .horizontal,
                isCompact: false,
                hidesTitles: self.appearance.hideTitles,
                customItemWidth: self.appearance.itemWidth,
                customItemHeight: self.appearance.itemHeight
            )),
            environment: {},
            containerSize: CGSize(width: availableWidth - 24, height: self.previewContainer.bounds.height)
        )
        if let view = self.preview.view {
            if view.superview == nil {
                self.previewContainer.addSubview(view)
            }
            view.frame = CGRect(x: (availableWidth - size.width) / 2, y: (self.previewContainer.bounds.height - size.height) / 2, width: size.width, height: size.height)
        }
    }

    @objc private func togglesChanged(_ control: UISwitch) {
        if control === self.callsSwitch {
            let showCalls = !control.isOn
            self.showCalls = showCalls
            self.disposables.add(updateCallListSettingsInteractively(accountManager: self.context.sharedContext.accountManager, {
                $0.withUpdatedShowTab(showCalls)
            }).start())
        } else {
            self.appearance.hideNews = self.newsSwitch.isOn
            self.appearance.hideChats = self.chatsSwitch.isOn
            self.appearance.hideTitles = self.titlesSwitch.isOn
            self.appearance.usesCustomWidth = self.widthSwitch.isOn
            self.appearance.usesCustomHeight = self.heightSwitch.isOn
            self.appearance.save()
        }
        self.updateControls()
        self.updatePreview()
    }

    @objc private func slidersChanged() {
        self.appearance.width = Int(self.widthSlider.value.rounded())
        self.appearance.height = Int(self.heightSlider.value.rounded())
        self.appearance.save()
        self.updateDimensionLabels()
        self.updatePreview()
    }
}
