# FlaxEditor

自用的轻量 macOS 文本编辑器（AppKit + TextKit 1，紧凑工具风）。

## 路线
- [x] v0.1 能用：NSDocument + NSTextView、行号、编码/换行符识别与切换、查找替换（含正则）、主题
- [x] v0.2 项目：打开文件夹、侧栏文件树 + 监听、快速打开、文件夹内搜索
- [x] v0.3 批量操作：行排序 / 去重 / 反转 / 移动 / 合并 / 过滤等纯函数层 + 命令面板
- [ ] v0.4 高亮：正则语法定义，按需接 tree-sitter

## 快捷键（项目）
- ⇧⌘O 打开文件夹　⌘P 快速打开　⇧⌘F 在文件夹中查找　⌃⌘S 显示/隐藏侧栏

## 快捷键（文本）
- ⇧⌘P 命令面板（列出所有可用菜单命令）
- ⌥⌘↑ / ⌥⌘↓ 上移 / 下移行　⇧⌘D 复制行　⇧⌘K 删除行　⌃⌘J 合并行
- 「文本」菜单：排序、按模式排序、去重、反转、打乱、删行尾空白、删空行、过滤行、大小写转换。
  有选区时作用于选中的整行，没有选区时作用于全文（移动 / 复制 / 删除 / 合并作用于光标所在行）

## 构建
```sh
xcodebuild -project FlaxEditor.xcodeproj -scheme FlaxEditor -configuration Debug SYMROOT="$PWD/build" COMPILER_INDEX_STORE_ENABLE=NO build
```
需要 Xcode 16+（工程使用文件夹同步分组，新增源文件无需改工程）。依赖本地包 `Packages/EditorCore`，需用 `-scheme` 构建。

## 测试
```sh
cd Packages/EditorCore && swift test
```
行操作、模糊匹配等纯函数的单元测试，不需要 Xcode 构建。

## 安装
```sh
scripts/install.sh            # Release 构建 → 安装到 /Applications → 刷新 LaunchServices → 启动
scripts/install.sh --no-launch
```
会先退出正在运行的 FlaxEditor；/Applications 不可写时装到 `~/Applications`。每个阶段完成后用它安装试用。

## 目录
- `FlaxEditor/App` 启动、主菜单、命令面板（纯代码，无 storyboard）
- `FlaxEditor/Document` NSDocument 与窗口
- `FlaxEditor/Editor` 文本视图、行号栏、状态栏
- `FlaxEditor/Find` 查找替换栏
- `FlaxEditor/Project` 项目窗口：侧栏文件树、快速打开、文件夹内搜索
- `FlaxEditor/Core` 与 UI 无关的纯逻辑（编码、换行符、行索引、查找、目录扫描、模糊匹配、文件夹搜索、FSEvents 监听）
- `FlaxEditor/Theme` 主题与设置
- `Packages/EditorCore` 本地 Swift 包（仅 Foundation）：行操作、模糊匹配、查找正则，带单元测试
