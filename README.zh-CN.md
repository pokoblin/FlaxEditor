<p align="center">
  <img src="design/AppIcon-1024.png" width="144" alt="FlaxEditor">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">
  小巧、快速的 macOS 原生文本编辑器。<br>
  专为笔记、Markdown 和纯文本打造，每个命令都触手可及。
</p>

<p align="center">
  <a href="https://github.com/pokoblin/FlaxEditor/releases/latest"><b>下载</b></a>
  &nbsp;·&nbsp; <a href="#功能">功能</a>
  &nbsp;·&nbsp; <a href="#快捷键">快捷键</a>
  &nbsp;·&nbsp; <a href="#从源码构建">构建</a>
</p>

<p align="center">
  <sub><a href="README.md">English</a> · <a href="README.ja.md">日本語</a> · <b>简体中文</b> · <a href="README.zh-TW.md">繁體中文</a> · <a href="README.ko.md">한국어</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.es.md">Español</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.ru.md">Русский</a></sub>
</p>

<p align="center">
  <img src="docs/screenshots/bloom-dark.png" width="980" alt="Flax Bloom Dark 主题下，一篇 Markdown 旅行笔记和旁边的实时预览">
</p>

<h3 align="center">写 Markdown，直接看到成品</h3>

<p align="center">
  预览随输入更新，也随编辑器一起滚动。<br>
  支持表格、任务列表、Mermaid 图表和数学公式，还能导出为 PDF。
</p>

<p align="center">
  <img src="docs/screenshots/bloom-light.png" width="980" alt="Flax Bloom Light 主题下的纯文本行程表，五处“to confirm”各有一个光标">
</p>

<h3 align="center">一次改完所有地方</h3>

<p align="center">
  在每处相同文本上放一个光标，或者拖出一列，只需输入一次。<br>
  排序、清理、转换整段文本，都在“文本”菜单里。
</p>

## 功能

<table>
  <tr>
    <td width="50%" valign="top">
      <b>编辑</b><br>
      多光标、矩形选择、代码片段、单词补全、代码折叠，还能按指定宽度重排段落。
    </td>
    <td width="50%" valign="top">
      <b>查找和替换</b><br>
      正则表达式支持命名分组和大小写转换，可以查找当前文稿、所有打开的文件或整个文件夹。
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>文本工具</b><br>
      行排序、筛选、编号和去重；转换 Unicode 规范形式、URL、Base64、HTML 实体、JSON 和 XML。
    </td>
    <td valign="top">
      <b>文件夹和标签</b><br>
      文件树、快速打开、大纲和拆分编辑器，还可以显示 Git 改动标记。
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>随时退出</b><br>
      按 ⌘Q 不会询问是否保存。下次启动时，窗口、标签和未保存的修改都会恢复。
    </td>
    <td valign="top">
      <b>各种文件</b><br>
      高亮 39 种语言，识别东亚文字编码，遵循 <code>.editorconfig</code>，打开大文件依然流畅。
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>你的风格</b><br>
      Flax Bloom 跟随系统切换浅色和深色。也可以从 20 个主题里挑选，或者用 JSON 自己写。
    </td>
    <td valign="top">
      <b>地道的 Mac 应用</b><br>
      纯 AppKit 构建，提供 11 种界面语言、可选的 iCloud Drive 同步，以及终端里的 <code>flax</code> 命令。
    </td>
  </tr>
</table>

## 安装

从[最新版本](https://github.com/pokoblin/FlaxEditor/releases/latest)下载 DMG，把 FlaxEditor 拖到“应用程序”。需要 macOS 13 或更高版本，支持 Apple 芯片和 Intel。

## 快捷键

<table>
  <tr>
    <td width="15%" align="right">⇧⌘P</td>
    <td width="35%">命令面板</td>
    <td width="15%" align="right">⌘D</td>
    <td width="35%">选择下一个相同项</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘P</td>
    <td width="35%">快速打开</td>
    <td width="15%" align="right">⌃⌘G</td>
    <td width="35%">选择全部相同项</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘F</td>
    <td width="35%">查找</td>
    <td width="15%" align="right">⌥ 拖动</td>
    <td width="35%">矩形选择</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌥⌘F</td>
    <td width="35%">查找并替换</td>
    <td width="15%" align="right">⌥⌘↑ / ⌥⌘↓</td>
    <td width="35%">上移 / 下移行</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘F</td>
    <td width="35%">在文件夹中查找</td>
    <td width="15%" align="right">⌃Q</td>
    <td width="35%">重排段落</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘V</td>
    <td width="35%">Markdown 预览</td>
    <td width="15%" align="right">⇧⌘T</td>
    <td width="35%">重新打开关闭的标签</td>
  </tr>
</table>

命令面板列出所有命令及其快捷键，都可以在 **设置 › 快捷键** 中修改。

## 从源码构建

需要 Xcode 16 或更高版本：

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

脚本会构建 Release 版本，安装到 `/Applications` 并打开。不依赖界面的核心部分是一个独立的 Swift 包，带有自己的测试：`cd Packages/EditorCore && swift test`。

## 许可

[MIT](LICENSE)。内置的主题、语法和库见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
