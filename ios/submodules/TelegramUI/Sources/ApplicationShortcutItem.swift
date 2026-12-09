import Foundation
import UIKit
import TelegramPresentationData
import DeviceAccess

enum ApplicationShortcutItemType: String {
    case search
    case compose
    case camera
    case savedMessages
    case account
    case appIcon
    case ghost
}

struct ApplicationShortcutItem: Equatable {
    let type: ApplicationShortcutItemType
    let title: String
    let subtitle: String?
}

@available(iOS 9.1, *)
extension ApplicationShortcutItem {
    func shortcutItem() -> UIApplicationShortcutItem {
        let icon: UIApplicationShortcutIcon
        switch self.type {
            case .search:
                icon = UIApplicationShortcutIcon(type: .search)
            case .compose:
                icon = UIApplicationShortcutIcon(type: .compose)
            case .camera:
                icon = UIApplicationShortcutIcon(templateImageName: "Shortcuts/Camera")
            case .savedMessages:
                icon = UIApplicationShortcutIcon(templateImageName: "Shortcuts/SavedMessages")
            case .account:
                icon = UIApplicationShortcutIcon(templateImageName: "Shortcuts/Account")
            case .ghost:
                icon = UIApplicationShortcutIcon(templateImageName: "Shortcuts/Ghost")
            case .appIcon:
                icon = UIApplicationShortcutIcon(templateImageName: "Shortcuts/AppIcon")
        }
        return UIApplicationShortcutItem(type: self.type.rawValue, localizedTitle: self.title, localizedSubtitle: self.subtitle, icon: icon, userInfo: nil)
    }
}

func applicationShortcutItems(strings: PresentationStrings, otherAccountName: String?, ghostEnabled: Bool?) -> [ApplicationShortcutItem] {
    let firstItem: ApplicationShortcutItem
    if let ghostEnabled {
        firstItem = ApplicationShortcutItem(type: .ghost, title: ghostEnabled ? "Выключить призрака" : "Включить призрака", subtitle: nil)
    } else {
        firstItem = ApplicationShortcutItem(type: .search, title: strings.Common_Search, subtitle: nil)
    }
    let lastItem: ApplicationShortcutItem
    if let otherAccountName {
        lastItem = ApplicationShortcutItem(type: .account, title: strings.Shortcut_SwitchAccount, subtitle: otherAccountName)
    } else {
        lastItem = ApplicationShortcutItem(type: .appIcon, title: strings.Shortcut_AppIcon, subtitle: nil)
    }
    return [
        firstItem,
        ApplicationShortcutItem(type: .compose, title: strings.Compose_NewMessage, subtitle: nil),
        ApplicationShortcutItem(type: .savedMessages, title: strings.Conversation_SavedMessages, subtitle: nil),
        lastItem
    ]
}
