import Foundation

/// 没选过主题时用的主题设置。换默认主题只影响第一次使用的人：以前用过的人没选过主题也保持原来的样子
public enum ThemeDefaults: String, Sendable {
    /// 2.2.2 及以前：跟随系统的「Match System」主题
    case classic
    /// 跟随系统外观，浅色和深色都用 Flax Bloom
    case flaxBloom

    /// stored：上次启动时记下的值；hasPreviousUse：启动时偏好里已经有内容
    public static func resolve(stored: String?, hasPreviousUse: Bool) -> ThemeDefaults {
        stored.flatMap(ThemeDefaults.init) ?? (hasPreviousUse ? .classic : .flaxBloom)
    }

    public var followsSystemAppearance: Bool { self == .flaxBloom }
    public var lightTheme: String { self == .flaxBloom ? "flax-bloom-light" : "paper" }
    public var darkTheme: String { self == .flaxBloom ? "flax-bloom-dark" : "night" }
}
