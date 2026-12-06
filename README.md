# FlaxEditor

自用的轻量 macOS 文本编辑器（AppKit + TextKit 1，紧凑工具风）。

## 路线
- [x] v0.1 能用：NSDocument + NSTextView、行号、编码/换行符识别与切换、查找替换（含正则）、主题
- [x] v0.2 项目：打开文件夹、侧栏文件树 + 监听、快速打开、文件夹内搜索
- [x] v0.3 批量操作：行排序 / 去重 / 反转 / 移动 / 合并 / 过滤等纯函数层 + 命令面板
- [x] v0.4 高亮：JSON 正则语法定义（21 种语言）、后台分词、⌘/ 注释、⌘] ⌘[ 缩进（tree-sitter 暂不接）

## 快捷键（项目）
- ⇧⌘O 打开文件夹　⌘P 快速打开　⇧⌘F 在文件夹中查找　⌃⌘S 显示/隐藏侧栏

## 快捷键（文本）
- ⇧⌘P 命令面板（列出所有可用菜单命令）
- ⌘/ 切换注释　⌘] / ⌘[ 增加 / 减少缩进
- ⌥⌘↑ / ⌥⌘↓ 上移 / 下移行　⇧⌘D 复制行　⇧⌘K 删除行　⌃⌘J 合并行
- 「文本」菜单：排序、按模式排序、去重、反转、打乱、删行尾空白、删空行、过滤行、大小写转换。
  有选区时作用于选中的整行，没有选区时作用于全文（移动 / 复制 / 删除 / 合并作用于光标所在行）

## 语法高亮
- 按文件名 → 扩展名 → 首行 `#!` 识别语言，新文档为纯文本；状态栏语言菜单或「格式 › 语法」可手动切换。
- 定义文件在 `Packages/EditorCore/Sources/EditorCore/Syntaxes/*.json`，格式见 `SyntaxHighlighting.swift` 里 `SyntaxFile` 的注释。
  规则键：comments strings characters attributes keywords values commands types variables numbers；
  每条规则为 words（词表）、regex（正则）或 begin/end（配对，可带 escape、multiline）。
- 所有规则合并成一个正则单遍扫描，先出现者优先，注释和字符串里的内容不会再被其他规则匹配。
  编辑后 0.15 秒在后台重新分词，只给可见区附近上色（layoutManager 临时属性，不进撤销栈）。
- 超过 300 万字符的文件只解析可见区前后约 6 万字符，滚动时补解析；跨越边界的块注释可能着色不准。

## 构建
```sh
xcodebuild -project FlaxEditor.xcodeproj -scheme FlaxEditor -configuration Debug SYMROOT="$PWD/build" COMPILER_INDEX_STORE_ENABLE=NO build
```
需要 Xcode 16+（工程使用文件夹同步分组，新增源文件无需改工程）。依赖本地包 `Packages/EditorCore`，需用 `-scheme` 构建。

## 测试
```sh
cd Packages/EditorCore && swift test
```
行操作、模糊匹配、语法分词（各语言快照 + 1MB 性能）、注释 / 缩进等纯函数的单元测试，不需要 Xcode 构建。

## 安装
```sh
scripts/install.sh            # Release 构建 → 安装到 /Applications → 刷新 LaunchServices → 启动
scripts/install.sh --no-launch
```
会先退出正在运行的 FlaxEditor；/Applications 不可写时装到 `~/Applications`。每个阶段完成后用它安装试用。

## 目录
- `FlaxEditor/App` 启动、主菜单、命令面板（纯代码，无 storyboard）
- `FlaxEditor/Document` NSDocument 与窗口
- `FlaxEditor/Editor` 文本视图、行号栏、状态栏、语法高亮调度
- `FlaxEditor/Find` 查找替换栏
- `FlaxEditor/Project` 项目窗口：侧栏文件树、快速打开、文件夹内搜索
- `FlaxEditor/Core` 与 UI 无关的纯逻辑（编码、换行符、行索引、查找、目录扫描、模糊匹配、文件夹搜索、FSEvents 监听）
- `FlaxEditor/Theme` 主题与设置
- `Packages/EditorCore` 本地 Swift 包（仅 Foundation）：行操作、模糊匹配、查找正则、语法定义与分词、注释 / 缩进，带单元测试
