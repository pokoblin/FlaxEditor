# FlaxEditor

自用的轻量 macOS 文本编辑器（AppKit + TextKit 1，紧凑工具风）。

## 路线
- [x] v0.1 能用：NSDocument + NSTextView、行号、编码/换行符识别与切换、查找替换（含正则）、主题
- [x] v0.2 项目：打开文件夹、侧栏文件树 + 监听、快速打开、文件夹内搜索
- [ ] v0.3 批量操作：行排序 / 去重 / 反转 / 移动 / 合并 / 过滤等纯函数层 + 命令面板
- [ ] v0.4 高亮：正则语法定义，按需接 tree-sitter

## 快捷键（项目）
- ⇧⌘O 打开文件夹　⌘P 快速打开　⇧⌘F 在文件夹中查找　⌃⌘S 显示/隐藏侧栏

## 构建
```sh
xcodebuild -project FlaxEditor.xcodeproj -target FlaxEditor -configuration Debug build
```
需要 Xcode 16+（工程使用文件夹同步分组，新增源文件无需改工程）。

## 安装
```sh
scripts/install.sh            # Release 构建 → 安装到 /Applications → 刷新 LaunchServices → 启动
scripts/install.sh --no-launch
```
会先退出正在运行的 FlaxEditor；/Applications 不可写时装到 `~/Applications`。每个阶段完成后用它安装试用。

## 目录
- `FlaxEditor/App` 启动与主菜单（纯代码，无 storyboard）
- `FlaxEditor/Document` NSDocument 与窗口
- `FlaxEditor/Editor` 文本视图、行号栏、状态栏
- `FlaxEditor/Find` 查找替换栏
- `FlaxEditor/Project` 项目窗口：侧栏文件树、快速打开、文件夹内搜索
- `FlaxEditor/Core` 与 UI 无关的纯逻辑（编码、换行符、行索引、查找、目录扫描、模糊匹配、文件夹搜索、FSEvents 监听）
- `FlaxEditor/Theme` 主题与设置
