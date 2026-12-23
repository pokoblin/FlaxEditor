<p align="center">
  <img src="design/AppIcon-1024.png" width="128" alt="FlaxEditor 图标">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">轻量的 macOS 原生文本编辑器，基于 AppKit 构建。</p>

<p align="center">
  <a href="README.md">English</a> · <a href="README.ja.md">日本語</a> · <b>简体中文</b> · <a href="README.zh-TW.md">繁體中文</a> · <a href="README.ko.md">한국어</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.es.md">Español</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.ru.md">Русский</a>
</p>

![项目窗口（Tokyo Night 主题）：文件树、标签和 Swift 文件的 tree-sitter 高亮](docs/screenshots/project.png)

FlaxEditor 是一款小巧、快速的代码和纯文本编辑器。它可以打开单个文件或整个文件夹，为 39 种语言提供语法高亮（其中 16 种使用 tree-sitter），能预览 Markdown 并导出为 PDF，所有命令都只需一次按键。没有 Electron，没有插件，没有后台服务。

## 亮点

- **原生、轻量。** 纯 AppKit 和 TextKit，打开超大文件也流畅。
- **tree-sitter 高亮**：支持 15 种语言，每次编辑都增量解析。
- **多光标**与矩形选择、代码片段、单词补全、代码折叠。
- **Markdown 预览**：与编辑器左右并排、同步滚动，并可导出 PDF。
- **项目**：文件树、标签、⌘P 快速打开、在文件夹中查找、大纲。
- **查找与替换窗口**：正则表达式支持命名分组和大小写转换，可在所有打开的文档中查找，结果按文件分组。
- **批量文本工具**：多重替换、行操作和文本变换。
- **随时退出。** ⌘Q 从不询问是否保存，下次启动时恢复所有窗口、标签和未保存的改动。
- **20 套主题**，支持自定义 JSON 主题，界面支持 11 种语言。

## 功能

### 编辑

![单词出现的每一处都放上光标，共五个](docs/screenshots/multi-cursor.png)

- 多光标：⌘D 选中下一处相同文本，⌃⌘G 选中全部，⌃⇧↑ / ⌃⇧↓ 在上方或下方加光标，⌥ 拖动进行矩形选择，⇧⌘L 把选区拆成每行一个
- 括号匹配、自动补全括号、按语言的智能缩进和代码折叠
- 按语法扩大 / 缩小选区（⌃⇧⌘→ / ⌃⇧⌘←）：单词、字符串、括号、语句、函数，多光标各自扩
- 选中文字后输入引号或括号直接包住；Markdown 里 * _ ~ 也可以
- 粘性滚动：顶部固定显示所在的函数、类型或标题，点一下跳过去
- 重排段落（⌃Q）：按设定宽度重新折行，保留注释符、引用符和列表缩进
- 在 Markdown 列表里按回车自动续行：无序、有序（后面的编号随之更新）和任务列表都支持；在空项上按回车结束列表
- 高亮选中单词在文档中的其他位置
- 单词补全：来自当前文档、语言关键字、其他已打开的标签和代码片段
- 代码片段支持 Tab 跳转和同步编辑的占位符，可以用 JSON 添加自己的片段
- 移动、复制、删除、合并行，切换注释，按子词移动
- 用任意 Shell 命令过滤选区（⌥⌘|）
- 按语言配置自己的格式化命令（如 `prettier --stdin-filepath {file}`），在 ⌘S 保存时或用 **文本 › 立即格式化** 运行；只替换有变化的行，光标和折叠保持不变（**设置 › 文件**）

### 语法高亮

- tree-sitter 支持 Swift、Python、JavaScript、TypeScript / TSX、JSON、Go、Rust、C、C++、Bash、Markdown、HTML、CSS 和 YAML：每次编辑增量解析，只查询可见区域，Markdown 代码块和 HTML 的 `<script>` / `<style>` 中的嵌入语言也会上色；大纲和代码折叠也按语法树计算
- 其他语言（Java、Kotlin、Objective-C、SQL、XML、Dockerfile、Makefile、C#、PHP、Ruby、Lua、TOML、LaTeX…）、超大文件，以及在 **设置 › 语法** 中关闭 tree-sitter 时，使用正则表达式定义
- 可以用自己的 JSON 语法定义新增或覆盖语言，并把扩展名映射到它们

### Markdown 预览与 PDF 导出

![README 与实时预览并排，含表格、Mermaid 图、公式和任务列表](docs/screenshots/markdown-preview.png)

- ⇧⌘V 在「仅编辑」「编辑与预览并排」「仅预览」之间切换
- GitHub 风格 Markdown：表格、任务列表、删除线、提示块和裸链接；代码块使用编辑器的 tree-sitter 高亮和主题配色
- 边输入边更新，只替换变化的块；编辑器和预览同步滚动
- 默认安全：页面脚本不运行，远程图片在开启前不加载；本地图片和指向其他 `.md` 文件的链接正常可用
- 工具条可选择正文字体和代码字体，并缩放文字
- **文件 › 导出为 PDF…** 按纸张大小分页，带标题书签、页码和可点击的链接
- 把图片粘贴或拖进 Markdown 文件：图片存到文档旁的 `assets` 文件夹，并插入相对路径链接

### 项目与标签

- 打开文件夹即有随磁盘变化更新的文件树、当前文件的大纲，以及在文件夹中查找（⇧⌘F），未保存的改动也会被搜到
- 把文件夹拖到编辑窗口里，就以这个文件夹打开项目窗口
- 直接在文件树里新建、重命名文件和文件夹，或移到废纸篓；重命名后，已打开的标签会跟着更新
- ⌘P 快速打开按模糊匹配查找文件；不在项目窗口时搜索已打开的标签
- 标签支持预览模式、按最近使用顺序切换（⌃Tab）和重新打开已关闭的标签（⇧⌘T）
- 每个项目记住自己的标签和光标位置
- **显示 › 分屏编辑**：在右侧（⌘\）或下方（⌥⌘\）再开一栏，显示同一文件或另一个文件；标签和文件树的右键菜单可以「在分屏中打开」

### 命令面板

- ⇧⌘P 列出所有菜单命令及其快捷键，输入几个字母即可执行
- 跳转到符号（⌃6）和转到行（⌘L，也支持 `行:列`）

### 查找与替换

![查找与替换窗口在所有打开的文档中查找，全部查找的结果按文件分组](docs/screenshots/find-replace.png)

- 浮动的查找与替换窗口（⌘F、⌥⌘F）：多行输入框、查找和替换历史，输入时实时显示匹配数
- 可在当前文档、选区或所有打开的文档中查找
- 正则表达式支持命名分组；替换内容可用 `$1`、`${name}`，以及 `\U` `\L` `\E` 和 `\u` `\l` 转换大小写；「插入正则」菜单和随界面语言显示的内置语法参考
- 全部查找（⌥⌘G）按文档分组列出每个匹配；单击或用 ↑↓ 跳转，⌘↩ 只替换选中的结果；「选中全部匹配」把它们变成多光标
- 多重替换（⌥⇧⌘F）按顺序执行一组规则，一步撤销，显示每条规则的命中数并标出写错的正则；规则组可命名保存、导入和导出

### 文本工具

- 行：排序（也可按模式或长度）、删除或统计重复行、反转、打乱、过滤、大小写转换、行编号、添加前缀或后缀
- 文本 › 变换：全角 ↔ 半角、Unicode 规范化（NFC、NFD、NFKC、NFKD、NFKC Casefold）、URL 和 Base64 编码 / 解码、HTML 实体与 JSON 字符串转义、JSON 和 XML 格式化或压缩、缩进转为空格或制表符、合并连续空行
- 用引号、括号或任意自定义的一对文字包裹选区
- 状态栏可显示字数统计：字符、单词、行或字节，有选区时统计选中部分

### 文件与会话

- 自动识别编码和换行符（UTF-8、UTF-16、GB18030、Big5、Shift_JIS、EUC-KR…），可在状态栏一键转换
- 支持 `.editorconfig`：按文件应用缩进、换行符、新文件编码、行尾空白和文末换行规则，状态栏显示规则来自哪个文件
- 大文件保持流畅：增量行索引、后台分词、只为可见部分上色
- ⌘Q 退出不弹保存提示；下次启动时恢复所有窗口、标签、光标和滚动位置、侧栏、未命名文档和未保存的改动
- **文件 › 版本历史…** 把文档和 macOS 保留的旧版本对比，一步恢复其中一个，可以撤销；崩溃后下次启动找回未保存的改动
- `flax` 命令行工具：`flax .` 打开文件夹，`flax file:42` 打开文件并跳到指定行，`git config --global core.editor "flax --wait"` 让 FlaxEditor 成为 Git 的编辑器（在**设置 › 通用 › 命令行工具**中安装）

### 外观与设置

- 20 套内置主题（Flax Graphite、Flax Bloom、One Dark、Dracula、Monokai、Nord、Tokyo Night、Gruvbox、Catppuccin、Solarized、GitHub…）、自定义 JSON 主题，可分别指定跟随系统的浅色和深色主题
- 行号（可选显示 Git 改动标记：上次提交以来新增、修改、删除的行）、高亮当前行、不可见字符、缩进参考线、可调字重和行高
- 设置中的改动即时生效；任何菜单命令都能改快捷键；可导出、导入或重置全部设置
- 可选的 iCloud 云盘同步：设置、快捷键和自定义主题、语法、片段在你的多台 Mac 间同步；没保存过的新文档关闭时存进 **iCloud 云盘 › FlaxEditor › Drafts**，不会丢（**设置 › 通用 › iCloud Drive**）
- 界面语言：英文、日文、简体中文、繁体中文、韩文、法文、德文、西班牙文、意大利文、葡萄牙文（巴西）和俄文，或跟随系统（**设置 › 通用 › 语言**）

## 性能

与 CotEditor 7.2.0 的对比，测试机为 MacBook Pro（M4 Pro，24 GB），macOS 27.2.1，2026 年 12 月。每个数值取 5 次的中位数（50 MB 文件为 3 次）。数值越小越好。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/benchmarks/performance-dark.svg">
  <img src="docs/benchmarks/performance-light.svg" alt="打开 1、10、50 MB 文件时的稳定时间和内存" width="880">
</picture>

| 测试 | 应用 | 窗口出现（ms） | 稳定（s） | 内存（MB） |
| --- | --- | ---: | ---: | ---: |
| 不带文件启动 | FlaxEditor | 300 | 0.35 | 44 |
|  | CotEditor | 388 | 0.63 | 49 |
| 4 KB Swift | FlaxEditor | 360 | 1.10 | 76 |
|  | CotEditor | 938 | 1.98 | 87 |
| 1 MB Swift | FlaxEditor | 376 | 1.27 | 110 |
|  | CotEditor | 952 | 1.87 | 141 |
| 10 MB Swift | FlaxEditor | 447 | 1.83 | 237 |
|  | CotEditor | 1046 | 10.12 | 633 |
| 50 MB Swift | FlaxEditor | 687 | 7.44 | 509 |
|  | CotEditor | 1390 | 141.38 | 3143 |
| 1 MB 纯文本 | FlaxEditor | 381 | 0.98 | 54 |
|  | CotEditor | 424 | 1.45 | 76 |
| 10 MB 纯文本 | FlaxEditor | 405 | 0.97 | 75 |
|  | CotEditor | 498 | 1.51 | 187 |
| 50 MB 纯文本 | FlaxEditor | 585 | 1.07 | 181 |
|  | CotEditor | 781 | 1.82 | 410 |

App 体积：FlaxEditor 22 MB，CotEditor 136 MB。

- **窗口出现**指从发出启动请求到文档窗口显示在屏幕上的时间。**稳定**一直计到 CPU 占用回落到空闲，包括加载、排版和语法高亮。**内存**是那一刻的物理内存占用，与活动监视器中的数值一致。
- 每项测试都用默认设置重新启动 App。代码文件是 FlaxEditor 自己的 Swift 源码重复拼接到指定大小，纯文本是生成的英文段落。
- 超过 300 万字符时，FlaxEditor 随滚动只高亮可见区附近的文本；超过 500 万字符时改用正则代替 tree-sitter。CotEditor 会高亮整个文件，10 MB 和 50 MB 代码文件上的差距主要来自这一点。
- 运行 `benchmarks/run.sh` 即可复现。脚本测的是两个 App 的副本，副本使用各自的 bundle ID，不会动到你的设置和打开的文档。测试方法见 [benchmarks/README.md](benchmarks/README.md)。

## 安装

需要 macOS 13 或更高版本；构建需要 Xcode 16 或更高版本。

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

`scripts/install.sh` 构建 Release 版本，安装到 `/Applications`（不可写时安装到 `~/Applications`），向 Launch Services 注册并打开。若 FlaxEditor 正在运行，会先请它退出。加 `--no-launch` 则不打开 App。

## 快捷键

| | |
| --- | --- |
| ⇧⌘P | 命令面板 |
| ⌘P | 快速打开 |
| ⌥⌘O | 打开文件夹 |
| ⌘T / ⇧⌘N | 新建标签 / 新建窗口 |
| ⌥⌘S | 全部保存 |
| ⇧⌘F | 在文件夹中查找 |
| ⌘F / ⌥⌘F | 查找 / 查找并替换 |
| ⌘G / ⇧⌘G | 查找下一个 / 上一个 |
| ⌘E / ⇧⌘E | 用所选内容查找 / 替换 |
| ⌥⌘G / ⌥⇧⌘G | 全部查找 / 选中全部匹配 |
| ⌥⇧⌘F | 多重替换 |
| ⌘L | 转到行 |
| ⌃6 | 跳转到符号 |
| ⌘D | 选择下一个相同项 |
| ⌃⌘G | 选择全部相同项 |
| ⌃⇧↑ / ⌃⇧↓ | 在上方 / 下方添加光标 |
| ⇧⌘L | 拆分选区到行 |
| ⌘/ | 切换注释 |
| ⌘] / ⌘[ | 增加 / 减少缩进 |
| ⌥⌘↑ / ⌥⌘↓ | 上移 / 下移行 |
| ⇧⌘D / ⇧⌘K | 复制行 / 删除行 |
| ⌃⌘J | 合并行 |
| ⌃⇧⌘→ / ⌃⇧⌘← | 扩大 / 缩小选区 |
| ⌃Q | 重排段落 |
| ⌃M | 跳到匹配括号 |
| ⌥⌘← / ⌥⌘→ | 折叠 / 展开 |
| ⌥⌘\| | 通过 Shell 命令过滤 |
| ⌥Esc | 补全单词 |
| ⌘} / ⌘{ | 下一个 / 上一个标签 |
| ⌘1 … ⌘9 | 跳到第 n 个标签（⌘9：最后一个） |
| ⌃Tab | 切换到最近使用的标签 |
| ⇧⌘T | 重新打开关闭的标签 |
| ⌃⌘S | 显示 / 隐藏侧栏 |
| ⇧⌘V | Markdown 预览：编辑 → 并排 → 预览 |
| ⌘+ / ⌘- / ⌘0 | 放大 / 缩小 / 实际大小 |

所有快捷键都可以在 **设置 › 快捷键** 中修改。

## 更新内容

- **1.7.0** 新的查找与替换窗口：可在所有打开的文档中查找，替换支持命名分组和大小写转换，带历史记录和内置正则语法参考；把文件夹拖到编辑窗口即可打开为项目
- **1.6.0** 打字时增量更新语法高亮，查找在后台进行，被其他应用修改的文件自动重新载入
- **1.5.0** 分屏编辑、并排对比、版本历史、iCloud 云盘同步、粘性滚动，Markdown 预览支持 Mermaid 和公式
- **1.4.0** 新增 7 种界面语言：韩文、法文、德文、西班牙文、意大利文、葡萄牙文（巴西）和俄文
- **1.3.0** 预览工具条：选择字体、缩放文字；导出 PDF 沿用这些设置
- **1.2.0** 将 Markdown 导出为 PDF，带标题书签、页码和自定义字体
- **1.1.0** Markdown 预览：并排视图、同步滚动、与主题一致的代码高亮
- **1.0.2** 不在项目窗口时，⌘P 快速打开搜索已打开的标签
- **1.0.1** 标准 macOS 快捷键：新建标签、新建窗口、全部保存、打印、按子词移动等
- **1.0.0** 首个稳定版

## 从源码构建

```sh
# 构建
xcodebuild -project FlaxEditor.xcodeproj -scheme FlaxEditor -configuration Debug SYMROOT="$PWD/build" build

# 编辑器核心的单元测试（不需要 Xcode 构建）
cd Packages/EditorCore && swift test

# 检查每条界面文字在每种支持的语言里都有翻译
scripts/check-localizations.py
```

项目使用与文件夹同步的分组，新增源文件无需改动工程。界面文字在 String Catalog `FlaxEditor/Localizable.xcstrings` 中（开发语言：英文）。

| 路径 | 内容 |
| --- | --- |
| `FlaxEditor/App` | App 代理、主菜单、命令面板（纯代码，没有 storyboard） |
| `FlaxEditor/Document` | NSDocument 和单文件窗口 |
| `FlaxEditor/Editor` | 文本视图、行号栏与折叠、状态栏、高亮、Markdown 预览和 PDF 导出 |
| `FlaxEditor/Find` | 查找与替换窗口、全部查找结果、正则语法参考、多重替换面板 |
| `FlaxEditor/Project` | 项目窗口：文件树、标签、快速打开、文件夹搜索 |
| `FlaxEditor/Settings` | 设置窗口和各个面板 |
| `Packages/EditorCore` | 与界面无关的 Swift 包，含单元测试：语法定义和 tree-sitter 查询、主题、行操作、多光标、代码片段、补全、多重替换、文本变换、Markdown 转 HTML |
| `design/` | App 图标原图及其生成脚本 |

## 许可

FlaxEditor 以 [MIT 许可证](LICENSE) 发布。内置主题改编自其他项目；tree-sitter、SwiftTreeSitter、各语言语法、swift-markdown 和 cmark-gfm 按其 MIT、BSD 和 Apache 2.0 许可使用，详见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
