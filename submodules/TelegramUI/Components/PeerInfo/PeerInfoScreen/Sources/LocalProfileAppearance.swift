import Foundation
import TelegramCore
import AccountContext

enum SidegramProfileDetail: String, CaseIterable {
    case registration, accountId, datacenter

    var title: String {
        switch self {
        case .registration: return "Дата регистрации"
        case .accountId: return "ID аккаунта"
        case .datacenter: return "Дата-центр"
        }
    }

    var inMore: Bool {
        get { UserDefaults.standard.bool(forKey: "Sidegram.ProfileDetailInMore." + self.rawValue) }
        nonmutating set {
            UserDefaults.standard.set(newValue, forKey: "Sidegram.ProfileDetailInMore." + self.rawValue)
            NotificationCenter.default.post(name: SidegramProfilePalette.changed, object: nil)
        }
    }

    var placement: String {
        if inMore { return "В меню «Ещё»" }
        return self == .registration ? "Под информацией" : "В информации профиля"
    }
}

struct LocalProfileAppearance: Codable {
    var username: String?
    var phoneNumber: String?
    var badgeEmojiFileId: Int64?
    var badgeStarsEnabled: Bool? = nil
    var localPremiumEnabled: Bool? = nil
    var localPremiumStatusId: Int64? = nil
    var localPremiumStatusExpiration: Int32? = nil

    var emojiStatus: PeerEmojiStatus? {
        guard self.localPremiumEnabled == true, let fileId = self.localPremiumStatusId else {
            return nil
        }
        if let expiration = self.localPremiumStatusExpiration, Double(expiration) <= Date().timeIntervalSince1970 {
            return nil
        }
        return PeerEmojiStatus(content: .emoji(fileId: fileId), expirationDate: self.localPremiumStatusExpiration)
    }
    var hidePhoneNumber: Bool? = nil
    var fullProfileColorEnabled: Bool? = nil
    var hidePostStoryButton: Bool? = nil
    var showAccountId: Bool? = nil
    var showDatacenter: Bool? = nil

    func accountDetails(context: AccountContext) -> (id: String, datacenter: String)? {
        let id = self.showAccountId == true ? "ID \(context.account.peerId.id._internalGetInt64Value())" : ""
        let datacenter = self.showDatacenter == true ? "DC \(context.account.network.datacenterId)" : ""
        return id.isEmpty && datacenter.isEmpty ? nil : (id, datacenter)
    }

    static let changed = Notification.Name("SidegramLocalProfileAppearanceChanged")

    static func load(peerId: Int64) -> LocalProfileAppearance {
        guard let url = try? SidegramAppearanceSync.localProfileURL(peerId: peerId), let data = try? Data(contentsOf: url),
              let value = try? PropertyListDecoder().decode(LocalProfileAppearance.self, from: data) else {
            return LocalProfileAppearance(username: nil, phoneNumber: nil, badgeEmojiFileId: nil)
        }
        return value
    }

    static func save(_ value: LocalProfileAppearance, peerId: Int64) {
        guard let url = try? SidegramAppearanceSync.localProfileURL(peerId: peerId) else {
            return
        }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            try encoder.encode(value).write(to: url, options: .atomic)
        } catch {
            return
        }
        NotificationCenter.default.post(name: changed, object: nil, userInfo: ["peerId": peerId])
    }
}
