import Foundation

public enum SidegramGiftAddressSettings {
    private static func key(accountPeerId: Int64) -> String {
        return "Sidegram.GiftTonDomainSuffix.\(accountPeerId)"
    }

    public static func label(accountPeerId: Int64) -> String? {
        return UserDefaults.standard.string(forKey: self.key(accountPeerId: accountPeerId))
    }

    public static func setLabel(_ text: String, accountPeerId: Int64) {
        let label = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = self.key(accountPeerId: accountPeerId)
        if label.isEmpty {
            UserDefaults.standard.removeObject(forKey: key)
        } else {
            UserDefaults.standard.set(label, forKey: key)
        }
    }

    public static func displayAddress(_ address: String, accountPeerId: Int64) -> String {
        guard address.lowercased().hasSuffix(".ton"), let label = self.label(accountPeerId: accountPeerId) else {
            return address
        }
        let suffix = label.hasPrefix(".") ? String(label.dropFirst()) : label
        guard !suffix.isEmpty else {
            return address
        }
        return String(address.dropLast(4)) + "." + suffix
    }
}
