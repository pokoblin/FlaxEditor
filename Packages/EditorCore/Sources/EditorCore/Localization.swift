import Foundation

/// 界面文字：以英文为键，由 App 的字符串表（Localizable.xcstrings）翻译。
/// EditorCore 自身不带字符串表；单元测试里 Bundle.main 没有对应条目，原样返回英文。
/// 这里用到的键在 App 的字符串表里标为手动维护（extractionState = manual）。
func L(_ key: String) -> String {
    Bundle.main.localizedString(forKey: key, value: key, table: nil)
}

/// 带参数的格式串（占位符同 String(format:)）
func L(_ format: String, _ arguments: CVarArg...) -> String {
    String(format: L(format), arguments: arguments)
}
