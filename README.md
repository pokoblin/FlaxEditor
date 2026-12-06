# FlaxEditor

自用的轻量 macOS 文本编辑器（AppKit + TextKit 1，紧凑工具风）。

## 路线
- [x] v0.1 能用：NSDocument + NSTextView、行号、编码/换行符识别与切换、查找替换（含正则）、主题
- [x] v0.2 项目：打开文件夹、侧栏文件树 + 监听、快速打开、文件夹内搜索
- [x] v0.3 批量操作：行排序 / 去重 / 反转 / 移动 / 合并 / 过滤等纯函数层 + 命令面板
- [x] v0.4 高亮：JSON 正则语法定义（21 种语言）、后台分词、⌘/ 注释、⌘] ⌘[ 缩进（tree-sitter 暂不接）
- [x] v0.5 大文件性能（增量行索引、查找延后刷新）、Shell 过滤选区、大纲（侧栏 + ⌃6）
- [x] v0.6 多光标 / 列选择、代码片段
- [ ] 之后候选：括号配对 / 自动补全 / 代码折叠、打开文件标签栏、设置面板 + 自定义语法目录、tree-sitter

## 快捷键（项目）
- ⇧⌘O 打开文件夹　⌘P 快速打开　⇧⌘F 在文件夹中查找　⌃⌘S 显示/隐藏侧栏
- 侧栏「文件 / 大纲 / 搜索」：大纲随光标高亮所在项，点击跳转

## 快捷键（文本）
- ⇧⌘P 命令面板（列出所有可用菜单命令）
- ⌘/ 切换注释　⌘] / ⌘[ 增加 / 减少缩进　⌃6 跳转到符号（模糊搜索大纲）
- ⌥⌘| 通过 Shell 命令过滤：选区（无选区为全文）作为 stdin 交给 `zsh -lc`，输出替换原文，一步撤销。
  项目窗口在项目根目录执行，否则在文件所在目录；10 秒超时；退出码非 0 或 stderr 有输出时不替换；记住最近 10 条命令
- ⌥⌘↑ / ⌥⌘↓ 上移 / 下移行　⇧⌘D 复制行　⇧⌘K 删除行　⌃⌘J 合并行
- 「文本」菜单：排序、按模式排序、去重、反转、打乱、删行尾空白、删空行、过滤行、大小写转换。
  有选区时作用于选中的整行，没有选区时作用于全文（移动 / 复制 / 删除 / 合并作用于光标所在行）

## 多光标
- ⌘D 选中光标所在的词，再按选中下一处相同文本（从词开始时只匹配整词）；⌃⌘G 选中全部相同项
- ⌃⇧↑ / ⌃⇧↓ 在上 / 下一行同列加光标（按显示列，制表符、中文和 emoji 按宽度对齐）
- ⇧⌘L 把选区拆成每行一个选区　⌥ 拖动矩形选择（宽度为 0 时每行一个光标，短行放在行尾）　⌥⌘ 点击加 / 减光标
- 多光标时输入、删除、回车（保持各行缩进）、方向键 / ⌥ / ⌘ 移动及 ⇧ 扩选同时作用于每个光标，一次编辑一步撤销；
  拷贝时各选区按行拼接，粘贴的行数等于光标数时一行对一个光标；输入法组字先在第一个光标处显示，确认后写进所有光标
- Esc、鼠标点击或撤销回到单个光标；菜单在「编辑 › 多光标」

## 代码片段
- 输入前缀后按 Tab 展开（只在前缀紧贴光标、且当前语言有该片段时；否则 Tab 照常），也可用「文本 › 插入片段」或命令面板
- Tab / ⇧Tab 在占位符间跳转，编号相同的占位符成为多光标同步编辑，到 `$0` 或按 Esc 结束；还没到的占位符有淡框提示
- 内置片段：`Packages/EditorCore/Sources/EditorCore/Snippets/*.json`；自己的片段放在
  `~/Library/Application Support/FlaxEditor/Snippets/*.json`（「插入片段 › 打开片段文件夹」，里面有格式说明），改完立即生效
- 格式：`{"scope": "Swift", "snippets": [{"name": "…", "prefix": "…", "body": ["…"]}]}`，body 支持 `$1`、`${1:默认}`、`$0`、
  `${SELECTION}` `${CLIPBOARD}` `${DATE}` `${TIME}` `${FILENAME}`；`\t` 换成文档缩进，续行补上当前行缩进

## 语法高亮
- 按文件名 → 扩展名 → 首行 `#!` 识别语言，新文档为纯文本；状态栏语言菜单或「格式 › 语法」可手动切换。
- 定义文件在 `Packages/EditorCore/Sources/EditorCore/Syntaxes/*.json`，格式见 `SyntaxHighlighting.swift` 里 `SyntaxFile` 的注释。
  规则键：comments strings characters attributes keywords values commands types variables numbers；
  每条规则为 words（词表）、regex（正则）或 begin/end（配对，可带 escape、multiline）。
- 所有规则合并成一个正则单遍扫描，先出现者优先，注释和字符串里的内容不会再被其他规则匹配。
  编辑后 0.15 秒在后台重新分词，只给可见区附近上色（layoutManager 临时属性，不进撤销栈）。
- 超过 300 万字符的文件只解析可见区前后约 6 万字符，滚动时补解析；跨越边界的块注释可能着色不准。
- 大纲规则写在定义文件的 `outline` 里（逐行正则 + 名称捕获组 + 种类），与高亮在同一轮后台解析中提取，
  落在注释、字符串里的匹配会被排除（`// MARK:` 这类规则用 `inComments` 只在注释里匹配）。

## 构建
```sh
xcodebuild -project FlaxEditor.xcodeproj -scheme FlaxEditor -configuration Debug SYMROOT="$PWD/build" COMPILER_INDEX_STORE_ENABLE=NO build
```
需要 Xcode 16+（工程使用文件夹同步分组，新增源文件无需改工程）。依赖本地包 `Packages/EditorCore`，需用 `-scheme` 构建。

## 测试
```sh
cd Packages/EditorCore && swift test
```
行操作、模糊匹配、语法分词（各语言快照 + 1MB 性能）、大纲、注释 / 缩进、增量行索引、Shell 命令、多光标、代码片段等的单元测试，不需要 Xcode 构建。

## 安装
```sh
scripts/install.sh            # Release 构建 → 安装到 /Applications → 刷新 LaunchServices → 启动
scripts/install.sh --no-launch
```
会先请正在运行的 FlaxEditor 正常退出（不强制结束；有未保存的文档时会停下来等你处理）；/Applications 不可写时装到 `~/Applications`。每个阶段完成后用它安装试用。

## 目录
- `FlaxEditor/App` 启动、主菜单、命令面板（纯代码，无 storyboard）
- `FlaxEditor/Document` NSDocument 与窗口
- `FlaxEditor/Editor` 文本视图（含多光标、片段跳转）、行号栏、状态栏、语法高亮调度、大纲视图、Shell 过滤、片段菜单
- `FlaxEditor/Find` 查找替换栏
- `FlaxEditor/Project` 项目窗口：侧栏文件树、快速打开、文件夹内搜索
- `FlaxEditor/Core` 与 UI 无关的逻辑（编码、换行符、目录扫描、文件夹搜索、FSEvents 监听）
- `FlaxEditor/Theme` 主题与设置
- `Packages/EditorCore` 本地 Swift 包（仅 Foundation）：行操作、模糊匹配、查找正则、语法定义与分词、大纲、注释 / 缩进、行索引、Shell 命令，带单元测试
