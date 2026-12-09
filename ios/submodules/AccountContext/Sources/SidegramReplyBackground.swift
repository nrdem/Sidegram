import Foundation

public enum SidegramReplyBackground: Int, CaseIterable {
    case standard
    case clean
    case nameplate

    public var title: String {
        switch self {
        case .standard: return "Обычный"
        case .clean: return "Чистый"
        case .nameplate: return "Украшение Sidegram"
        }
    }

    private static func key(for context: AccountContext) -> String {
        return "Sidegram.ReplyBackground.\(context.account.peerId.toInt64())"
    }

    public static func selected(for context: AccountContext) -> Self {
        let mode = Self(rawValue: UserDefaults.standard.integer(forKey: self.key(for: context))) ?? .standard
        return mode == .clean ? .standard : mode
    }

    public func select(for context: AccountContext) {
        UserDefaults.standard.set(self.rawValue, forKey: Self.key(for: context))
        SidegramAppearanceSync.shared.publish(context: context)
    }

    public static func memberNameplateKey(for context: AccountContext) -> String {
        return "Sidegram.MemberNameplate.\(context.account.peerId.toInt64())"
    }

    private static func replyNameplateKey(for context: AccountContext) -> String {
        return "Sidegram.ReplyNameplate.\(context.account.peerId.toInt64())"
    }

    public static func nameplateIdentifier(for context: AccountContext) -> String? {
        let defaults = UserDefaults.standard
        return defaults.string(forKey: self.replyNameplateKey(for: context))
            ?? defaults.string(forKey: self.memberNameplateKey(for: context))
    }

    public static func selectNameplate(_ identifier: String, for context: AccountContext) {
        UserDefaults.standard.set(identifier, forKey: self.replyNameplateKey(for: context))
        SidegramAppearanceSync.shared.publish(context: context)
    }

    public static func nameplateAsset(for context: AccountContext) -> String? {
        return self.nameplateIdentifier(for: context).map { "Settings/SidegramNameplate\($0)" }
    }
}
