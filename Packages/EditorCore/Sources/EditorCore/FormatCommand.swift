import Foundation

/// 「保存时格式化」的命令：文本从 stdin 进、stdout 出，只看退出码
public enum FormatCommand {
    public static let placeholder = "{file}"
    /// 文件路径放在这个环境变量里，命令行里只出现变量引用：路径里有什么字符都不会被当成命令执行
    static let variable = "FLAX_FILE"

    /// 把模板里的 {file} 换成带引号的变量引用；按所在的引号环境写，"{file}"、'{file}' 也对
    public static func expand(_ template: String) -> String {
        enum Quote { case none, single, double }
        var quote = Quote.none
        var result = ""
        var index = template.startIndex
        while index < template.endIndex {
            if template[index...].hasPrefix(placeholder) {
                switch quote {
                case .none: result += "\"${\(variable)}\""
                case .double: result += "${\(variable)}"
                case .single: result += "'\"${\(variable)}\"'"
                }
                index = template.index(index, offsetBy: placeholder.count)
                continue
            }
            let character = template[index]
            result.append(character)
            index = template.index(after: index)
            switch (character, quote) {
            case ("\\", .none), ("\\", .double):
                // 转义的下一个字符原样带过去
                if index < template.endIndex, !template[index...].hasPrefix(placeholder) {
                    result.append(template[index])
                    index = template.index(after: index)
                }
            case ("'", .none): quote = .single
            case ("'", .single): quote = .none
            case ("\"", .none): quote = .double
            case ("\"", .double): quote = .none
            default: break
            }
        }
        return result
    }

    public static func shell(template: String, text: String, file: URL, timeout: TimeInterval) -> ShellCommand {
        ShellCommand(command: expand(template), input: text, directory: file.deletingLastPathComponent(), timeout: timeout,
                     environment: [variable: file.path], failsOnStandardError: false)
    }

    public enum Failure: Error, Equatable, CustomStringConvertible {
        case command(ShellCommand.Failure)
        case emptyOutput

        public var description: String {
            switch self {
            case .command(let failure): return failure.description
            case .emptyOutput: return L("The command produced no output")
            }
        }
    }

    /// 命令的结果 → 要做的替换（只含有变化的部分；没有变化时为空）
    public static func replacements(for result: Result<String, ShellCommand.Failure>, original: String) -> Result<[TextReplacement], Failure> {
        switch result {
        case .failure(let failure): return .failure(.command(failure))
        case .success(let output):
            if output.isEmpty, !original.isEmpty { return .failure(.emptyOutput) }
            let text = output.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            return .success(LineDiff.replacements(from: original, to: text))
        }
    }
}
