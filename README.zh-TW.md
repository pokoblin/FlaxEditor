<p align="center">
  <img src="design/AppIcon-1024.png" width="144" alt="FlaxEditor">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">
  小巧、快速的 macOS 原生文字編輯器。<br>
  專為筆記、Markdown 和純文字打造，每個指令都觸手可及。
</p>

<p align="center">
  <a href="https://github.com/pokoblin/FlaxEditor/releases/latest"><b>下載</b></a>
  &nbsp;·&nbsp; <a href="#功能">功能</a>
  &nbsp;·&nbsp; <a href="#快速鍵">快速鍵</a>
  &nbsp;·&nbsp; <a href="#從原始碼建置">建置</a>
</p>

<p align="center">
  <sub><a href="README.md">English</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-CN.md">简体中文</a> · <b>繁體中文</b> · <a href="README.ko.md">한국어</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.es.md">Español</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.ru.md">Русский</a></sub>
</p>

<p align="center">
  <img src="docs/screenshots/bloom-dark.png" width="980" alt="Flax Bloom Dark 主題下，一篇 Markdown 旅行筆記和旁邊的即時預覽">
</p>

<h3 align="center">寫 Markdown，直接看到成品</h3>

<p align="center">
  預覽隨輸入更新，也隨編輯器一起捲動。<br>
  支援表格、任務列表、Mermaid 圖表和數學公式，還能輸出為 PDF。
</p>

<p align="center">
  <img src="docs/screenshots/bloom-light.png" width="980" alt="Flax Bloom Light 主題下的純文字行程表，五處「to confirm」各有一個游標">
</p>

<h3 align="center">一次改完所有地方</h3>

<p align="center">
  在每個相同項目上放一個游標，或拖移選取一欄，只需輸入一次。<br>
  排序、清理、轉換整段文字，都在「文字」選單裡。
</p>

## 功能

<table>
  <tr>
    <td width="50%" valign="top">
      <b>編輯</b><br>
      多游標、矩形選取、程式碼片段、單字補齊、程式碼摺疊，還能依指定寬度重排段落。
    </td>
    <td width="50%" valign="top">
      <b>尋找與取代</b><br>
      正規表示式支援命名群組和大小寫轉換，可以搜尋目前文件、所有打開的檔案或整個檔案夾。
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>文字工具</b><br>
      排序、篩選、編號和移除重複的行；轉換 Unicode 正規形式、URL、Base64、HTML 實體、JSON 和 XML。
    </td>
    <td valign="top">
      <b>檔案夾與標籤頁</b><br>
      檔案樹、快速打開、大綱和分割編輯器，還可以顯示 Git 更動標記。
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>隨時結束</b><br>
      按 ⌘Q 不會詢問是否儲存。下次啟動時，視窗、標籤頁和未儲存的更動都會回復。
    </td>
    <td valign="top">
      <b>各種檔案</b><br>
      標示 39 種語言的語法，辨識東亞文字編碼，遵循 <code>.editorconfig</code>，打開大型檔案依然流暢。
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>你的風格</b><br>
      Flax Bloom 跟隨系統切換淺色和深色。也可以從 20 個主題中挑選，或用 JSON 自己寫。
    </td>
    <td valign="top">
      <b>道地的 Mac App</b><br>
      純 AppKit 打造，提供 11 種介面語言、可選用的 iCloud Drive 同步，以及終端機裡的 <code>flax</code> 指令。
    </td>
  </tr>
</table>

## 安裝

從[最新版本](https://github.com/pokoblin/FlaxEditor/releases/latest)下載 DMG，將 FlaxEditor 拖到「應用程式」。需要 macOS 13 或以上版本，支援 Apple 晶片和 Intel。

## 快速鍵

<table>
  <tr>
    <td width="15%" align="right">⇧⌘P</td>
    <td width="35%">指令面板</td>
    <td width="15%" align="right">⌘D</td>
    <td width="35%">選取下一個相同項目</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘P</td>
    <td width="35%">快速打開</td>
    <td width="15%" align="right">⌃⌘G</td>
    <td width="35%">選取所有相同項目</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘F</td>
    <td width="35%">尋找</td>
    <td width="15%" align="right">⌥ 拖移</td>
    <td width="35%">矩形選取</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌥⌘F</td>
    <td width="35%">尋找與取代</td>
    <td width="15%" align="right">⌥⌘↑ / ⌥⌘↓</td>
    <td width="35%">上移 / 下移行</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘F</td>
    <td width="35%">在檔案夾中尋找</td>
    <td width="15%" align="right">⌃Q</td>
    <td width="35%">重排段落</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘V</td>
    <td width="35%">Markdown 預覽</td>
    <td width="15%" align="right">⇧⌘T</td>
    <td width="35%">重新打開已關閉的標籤頁</td>
  </tr>
</table>

指令面板列出所有指令及其快速鍵，都可以在 **設定 › 快速鍵** 中更改。

## 從原始碼建置

需要 Xcode 16 或以上版本：

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

指令稿會建置 Release 版本，安裝到 `/Applications` 並打開。不依賴介面的核心部分是獨立的 Swift 套件，附有自己的測試：`cd Packages/EditorCore && swift test`。

## 授權

[MIT](LICENSE)。內建的主題、語法和函式庫請見 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
