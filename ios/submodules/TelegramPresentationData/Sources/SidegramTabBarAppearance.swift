import Foundation

public struct SidegramTabBarAppearance: Codable, Equatable {
    public static let changed = Notification.Name("SidegramTabBarAppearanceChanged")
    public static let widths = 40 ... 110
    public static let heights = 40 ... 80
    private static let key = "Sidegram.TabBarAppearance"

    public var hideTitles = false
    public var hideChats = false
    public var hideNews = false
    public var usesCustomWidth = false
    public var usesCustomHeight = false
    public var width = 78
    public var height = 62

    public var itemWidth: CGFloat? {
        return self.usesCustomWidth ? CGFloat(min(Self.widths.upperBound, max(Self.widths.lowerBound, self.width))) : nil
    }

    public var itemHeight: CGFloat? {
        return self.usesCustomHeight ? CGFloat(min(Self.heights.upperBound, max(Self.heights.lowerBound, self.height))) : nil
    }

    public static func load() -> Self {
        guard let data = UserDefaults.standard.data(forKey: self.key),
              let value = try? JSONDecoder().decode(Self.self, from: data) else {
            return Self()
        }
        return value
    }

    public func save() {
        guard self != Self.load(), let data = try? JSONEncoder().encode(self) else {
            return
        }
        UserDefaults.standard.set(data, forKey: Self.key)
        NotificationCenter.default.post(name: Self.changed, object: nil)
    }
}
