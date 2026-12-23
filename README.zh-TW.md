<p align="center">
  <img src="design/AppIcon-1024.png" width="128" alt="FlaxEditor 圖示">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">輕巧的 macOS 原生文字編輯器，以 AppKit 打造。</p>

<p align="center">
  <a href="README.md">English</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-CN.md">简体中文</a> · <b>繁體中文</b> · <a href="README.ko.md">한국어</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.es.md">Español</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.ru.md">Русский</a>
</p>

![專案視窗（Tokyo Night 主題）：檔案樹、標籤頁和 Swift 檔案的 tree-sitter 高亮](docs/screenshots/project.png)

FlaxEditor 是一款小巧、快速的程式碼與純文字編輯器。它可以打開單一檔案或整個檔案夾，為 39 種語言提供語法突顯（其中 16 種使用 tree-sitter），能預覽 Markdown 並輸出為 PDF，所有指令都只需一次按鍵。沒有 Electron，沒有外掛，沒有背景服務。

## 特色

- **原生、輕巧。** 純 AppKit 與 TextKit，打開超大檔案也流暢。
- **tree-sitter 語法突顯**：支援 15 種語言，每次編輯都增量解析。
- **多游標**與矩形選取、程式碼片段、單字補齊、程式碼摺疊。
- **Markdown 預覽**：與編輯器左右並排、同步捲動，並可輸出 PDF。
- **專案**：檔案樹、標籤頁、⌘P 快速打開、在檔案夾中尋找、大綱。
- **尋找與取代視窗**：正規表示式支援具名群組和大小寫轉換，可在所有開啟的文件中尋找，結果依檔案分組。
- **批次文字工具**：多重取代、行操作和文字轉換。
- **隨時結束。** ⌘Q 從不詢問是否儲存，下次啟動時還原所有視窗、標籤頁和未儲存的變更。
- **20 套主題**，支援自訂 JSON 主題，介面支援 11 種語言。

## 功能

### 編輯

![單字出現的每一處都放上游標，共五個](docs/screenshots/multi-cursor.png)

- 多游標：⌘D 選取下一個相同項目，⌃⌘G 選取所有相同項目，⌃⇧↑ / ⌃⇧↓ 在上方或下方加入游標，⌥ 拖移進行矩形選取，⇧⌘L 將選取範圍分割成行
- 括號配對、自動補齊括號、依語言的智慧縮排和程式碼摺疊
- 依語法擴大 / 縮小選取範圍（⌃⇧⌘→ / ⌃⇧⌘←）：單字、字串、括號、陳述式、函式，多游標各自擴
- 選取文字後輸入引號或括號直接包住；Markdown 裡 * _ ~ 也可以
- 黏性捲動：頂部固定顯示所在的函式、型別或標題，點一下跳過去
- 重排段落（⌃Q）：依設定寬度重新換行，保留註解符號、引用符號和清單縮排
- 在 Markdown 清單中按 Return 自動接續：項目符號、編號（後面的編號會隨之更新）和任務清單都支援；在空項目上按 Return 則結束清單
- 突顯所選單字在文件中的其他位置
- 單字補齊：來自目前文件、語言關鍵字、其他已打開的標籤頁和程式碼片段
- 程式碼片段支援 Tab 跳轉和同步編輯的預留位置，可用 JSON 加入自己的片段
- 移動、複製、刪除、合併行，切換註解，按子詞移動
- 用任意 Shell 指令過濾選取範圍（⌥⌘|）
- 依語言設定自己的格式化指令（如 `prettier --stdin-filepath {file}`），在 ⌘S 儲存時或用 **文字 › 立即格式化** 執行；只取代有變化的行，游標和摺疊保持不變（**設定 › 檔案**）

### 語法突顯

- tree-sitter 支援 Swift、Python、JavaScript、TypeScript / TSX、JSON、Go、Rust、C、C++、Bash、Markdown、HTML、CSS 和 YAML：每次編輯增量解析，只查詢可見範圍，Markdown 程式碼區塊和 HTML 的 `<script>` / `<style>` 中的嵌入語言也會上色；大綱和程式碼摺疊也按語法樹計算
- 其他語言（Java、Kotlin、Objective-C、SQL、XML、Dockerfile、Makefile、C#、PHP、Ruby、Lua、TOML、LaTeX⋯）、超大檔案，以及在 **設定 › 語法** 中關閉 tree-sitter 時，使用正規表示式定義
- 可以用自己的 JSON 語法定義新增或覆寫語言，並將副檔名對應到它們

### Markdown 預覽與 PDF 輸出

![README 與即時預覽並排，含表格、Mermaid 圖、公式和工作清單](docs/screenshots/markdown-preview.png)

- ⇧⌘V 在「僅編輯」「編輯與預覽並排」「僅預覽」之間切換
- GitHub 風格 Markdown：表格、待辦清單、刪除線、提示區塊和裸連結；程式碼區塊使用編輯器的 tree-sitter 突顯和主題配色
- 邊輸入邊更新，只替換有變化的區塊；編輯器和預覽同步捲動
- 預設安全：頁面腳本不執行，遠端圖片在開啟前不載入；本機圖片和指向其他 `.md` 檔案的連結可正常使用
- 工具列可選擇內文字體和程式碼字體，並縮放文字
- **檔案 › 輸出為 PDF⋯** 依紙張大小分頁，附標題書籤、頁碼和可點按的連結
- 將影像貼上或拖入 Markdown 檔案：影像會存到文件旁的 `assets` 檔案夾，並插入相對路徑連結

### 專案與標籤頁

- 打開檔案夾即有隨磁碟變化更新的檔案樹、目前檔案的大綱，以及在檔案夾中尋找（⇧⌘F），未儲存的變更也會被搜尋到
- 把資料夾拖到編輯視窗裡，就以這個資料夾開啟專案視窗
- 直接在檔案樹中新增、重新命名檔案和檔案夾，或丟到垃圾桶；重新命名後，已打開的標籤頁會跟著更新
- ⌘P 快速打開以模糊比對尋找檔案；不在專案視窗時搜尋已打開的標籤頁
- 標籤頁支援預覽模式、依最近使用順序切換（⌃Tab）和重新打開已關閉的標籤頁（⇧⌘T）
- 每個專案記住自己的標籤頁和游標位置
- **顯示方式 › 分割編輯器**：在右側（⌘\）或下方（⌥⌘\）再開一欄，顯示同一檔案或另一個檔案；標籤頁和檔案樹的右鍵選單可以「在分割畫面中打開」

### 指令面板

- ⇧⌘P 列出所有選單指令及其快速鍵，輸入幾個字母即可執行
- 跳到符號（⌃6）和前往行（⌘L，也支援 `行:欄`）

### 尋找與取代

![尋找與取代視窗在所有開啟的文件中尋找，全部尋找的結果依檔案分組](docs/screenshots/find-replace.png)

- 浮動的尋找與取代視窗（⌘F、⌥⌘F）：多行輸入框、尋找和取代歷史，輸入時即時顯示符合數
- 可在目前文件、選取範圍或所有開啟的文件中尋找
- 正規表示式支援具名群組；取代內容可用 `$1`、`${name}`，以及 `\U` `\L` `\E` 和 `\u` `\l` 轉換大小寫；「插入正規表示式」選單和依介面語言顯示的內建語法參考
- 全部尋找（⌥⌘G）依文件分組列出每個符合項目；按一下或用 ↑↓ 跳轉，⌘↩ 只取代選取的結果；「選取全部符合項目」把它們變成多游標
- 多重取代（⌥⇧⌘F）依序執行一組規則，一步還原，顯示每條規則的符合數並標出寫錯的正規表示式；規則組可命名儲存、匯入和匯出

### 文字工具

- 行：排序（也可依模式或長度）、刪除或統計重複行、反轉、打亂、過濾、大小寫轉換、行編號、加上前綴或後綴
- 文字 › 轉換：全形 ↔ 半形、Unicode 正規化（NFC、NFD、NFKC、NFKD、NFKC Casefold）、URL 和 Base64 編碼 / 解碼、HTML 實體與 JSON 字串跳脫、JSON 和 XML 格式化或壓縮、縮排轉為空格或定位字元、合併連續空行
- 用引號、括號或任意自訂的一對文字包住選取範圍
- 狀態列可顯示字數統計：字元、單字、行或位元組，有選取範圍時統計所選部分

### 檔案與工作階段

- 自動辨識編碼和換行字元（UTF-8、UTF-16、GB18030、Big5、Shift_JIS、EUC-KR⋯），可在狀態列一鍵轉換
- 支援 `.editorconfig`：依檔案套用縮排、換行字元、新檔案編碼、行尾空白和檔尾換行規則，狀態列顯示規則來自哪個檔案
- 大檔案保持流暢：增量行索引、背景斷詞、只為可見部分上色
- ⌘Q 結束時不跳出儲存提示；下次啟動時還原所有視窗、標籤頁、游標和捲動位置、側邊欄、未命名文件和未儲存的變更
- **檔案 › 版本歷史…** 把文件和 macOS 保留的舊版本對照，一步還原其中一個，可以撤銷；當機後下次啟動找回未儲存的變更
- `flax` 命令列工具：`flax .` 打開檔案夾，`flax file:42` 打開檔案並跳到指定行，`git config --global core.editor "flax --wait"` 讓 FlaxEditor 成為 Git 的編輯器（在**設定 › 一般 › 命令列工具**中安裝）

### 外觀與設定

- 20 套內建主題（Flax Graphite、Flax Bloom、One Dark、Dracula、Monokai、Nord、Tokyo Night、Gruvbox、Catppuccin、Solarized、GitHub⋯）、自訂 JSON 主題，可分別指定跟隨系統的淺色和深色主題
- 行號（可選顯示 Git 變更標記：上次提交以來新增、修改、刪除的行）、突顯目前行、隱藏字元、縮排參考線、可調整字重和行高
- 設定中的變更立即生效；任何選單指令都能改快速鍵；可匯出、匯入或重置全部設定
- 可選的 iCloud 雲碟同步：設定、快速鍵和自訂主題、語法、片段在你的多台 Mac 間同步；沒儲存過的新文件關閉時存進 **iCloud 雲碟 › FlaxEditor › Drafts**，不會遺失（**設定 › 一般 › iCloud Drive**）
- 介面語言：英文、日文、簡體中文、繁體中文、韓文、法文、德文、西班牙文、義大利文、葡萄牙文（巴西）和俄文，或跟隨系統（**設定 › 一般 › 語言**）

## 效能

與 CotEditor 7.2.0 的比較，測試機為 MacBook Pro（M4 Pro，24 GB），macOS 27.2.1，2026 年 12 月。每個數值取 5 次的中位數（50 MB 檔案為 3 次）。數值越小越好。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/benchmarks/performance-dark.svg">
  <img src="docs/benchmarks/performance-light.svg" alt="開啟 1、10、50 MB 檔案時的穩定時間與記憶體" width="880">
</picture>

| 測試 | 應用程式 | 視窗出現（ms） | 穩定（s） | 記憶體（MB） |
| --- | --- | ---: | ---: | ---: |
| 不帶檔案啟動 | FlaxEditor | 300 | 0.35 | 44 |
|  | CotEditor | 388 | 0.63 | 49 |
| 4 KB Swift | FlaxEditor | 360 | 1.10 | 76 |
|  | CotEditor | 938 | 1.98 | 87 |
| 1 MB Swift | FlaxEditor | 376 | 1.27 | 110 |
|  | CotEditor | 952 | 1.87 | 141 |
| 10 MB Swift | FlaxEditor | 447 | 1.83 | 237 |
|  | CotEditor | 1046 | 10.12 | 633 |
| 50 MB Swift | FlaxEditor | 687 | 7.44 | 509 |
|  | CotEditor | 1390 | 141.38 | 3143 |
| 1 MB 純文字 | FlaxEditor | 381 | 0.98 | 54 |
|  | CotEditor | 424 | 1.45 | 76 |
| 10 MB 純文字 | FlaxEditor | 405 | 0.97 | 75 |
|  | CotEditor | 498 | 1.51 | 187 |
| 50 MB 純文字 | FlaxEditor | 585 | 1.07 | 181 |
|  | CotEditor | 781 | 1.82 | 410 |

App 大小：FlaxEditor 22 MB，CotEditor 136 MB。

- **視窗出現**指從發出啟動請求到文件視窗顯示在螢幕上的時間。**穩定**一直計到 CPU 使用率回落到閒置，包括載入、排版和語法高亮。**記憶體**是那一刻的實體記憶體用量，與「活動監視器」中的數值一致。
- 每項測試都以預設設定重新啟動 App。程式碼檔案是 FlaxEditor 自己的 Swift 原始碼重複拼接到指定大小，純文字是產生的英文段落。
- 超過 300 萬字元時，FlaxEditor 隨捲動只高亮可見區附近的文字；超過 500 萬字元時改用正規表示式代替 tree-sitter。CotEditor 會高亮整個檔案，10 MB 和 50 MB 程式碼檔案上的差距主要來自這一點。
- 執行 `benchmarks/run.sh` 即可重現。腳本測的是兩個 App 的副本，副本使用各自的 bundle ID，不會動到你的設定和開啟的文件。測試方法見 [benchmarks/README.md](benchmarks/README.md)。

## 安裝

需要 macOS 13 或以上版本；建置需要 Xcode 16 或以上版本。

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

`scripts/install.sh` 建置 Release 版本，安裝到 `/Applications`（無法寫入時安裝到 `~/Applications`），向 Launch Services 註冊並打開。若 FlaxEditor 正在執行，會先請它結束。加上 `--no-launch` 則不打開 App。

## 快速鍵

| | |
| --- | --- |
| ⇧⌘P | 指令面板 |
| ⌘P | 快速打開 |
| ⌥⌘O | 打開檔案夾 |
| ⌘T / ⇧⌘N | 新增標籤頁 / 新增視窗 |
| ⌥⌘S | 全部儲存 |
| ⇧⌘F | 在檔案夾中尋找 |
| ⌘F / ⌥⌘F | 尋找 / 尋找與取代 |
| ⌘G / ⇧⌘G | 尋找下一個 / 上一個 |
| ⌘E / ⇧⌘E | 使用所選範圍尋找 / 取代 |
| ⌥⌘G / ⌥⇧⌘G | 全部尋找 / 選取所有相符項目 |
| ⌥⇧⌘F | 多重取代 |
| ⌘L | 前往行 |
| ⌃6 | 跳到符號 |
| ⌘D | 選取下一個相同項目 |
| ⌃⌘G | 選取所有相同項目 |
| ⌃⇧↑ / ⌃⇧↓ | 在上方 / 下方加入游標 |
| ⇧⌘L | 將選取範圍分割成行 |
| ⌘/ | 切換註解 |
| ⌘] / ⌘[ | 增加 / 減少縮排 |
| ⌥⌘↑ / ⌥⌘↓ | 上移 / 下移行 |
| ⇧⌘D / ⇧⌘K | 複製行 / 刪除行 |
| ⌃⌘J | 合併行 |
| ⌃⇧⌘→ / ⌃⇧⌘← | 擴大 / 縮小選取範圍 |
| ⌃Q | 重排段落 |
| ⌃M | 跳到配對括號 |
| ⌥⌘← / ⌥⌘→ | 摺疊 / 展開 |
| ⌥⌘\| | 透過 Shell 指令過濾 |
| ⌥Esc | 補齊單字 |
| ⌘} / ⌘{ | 下一個 / 上一個標籤頁 |
| ⌘1 … ⌘9 | 跳到第 n 個標籤頁（⌘9：最後一個） |
| ⌃Tab | 切換到最近使用的標籤頁 |
| ⇧⌘T | 重新打開已關閉的標籤頁 |
| ⌃⌘S | 顯示 / 隱藏側邊欄 |
| ⇧⌘V | Markdown 預覽：編輯 → 並排 → 預覽 |
| ⌘+ / ⌘- / ⌘0 | 放大 / 縮小 / 實際大小 |

所有快速鍵都可以在 **設定 › 快速鍵** 中修改。

## 更新內容

- **1.7.0** 新的尋找與取代視窗：可在所有開啟的文件中尋找，取代支援具名群組和大小寫轉換，附歷史記錄和內建正規表示式參考；把資料夾拖到編輯視窗即可開啟為專案
- **1.6.0** 打字時增量更新語法高亮，尋找在背景進行，被其他應用程式修改的檔案自動重新載入
- **1.5.0** 分割編輯、並排比較、版本歷史、iCloud 雲碟同步、黏性捲動，Markdown 預覽支援 Mermaid 和公式
- **1.4.0** 新增 7 種介面語言：韓文、法文、德文、西班牙文、義大利文、葡萄牙文（巴西）和俄文
- **1.3.0** 預覽工具列：選擇字體、縮放文字；輸出 PDF 沿用這些設定
- **1.2.0** 將 Markdown 輸出為 PDF，附標題書籤、頁碼和自訂字體
- **1.1.0** Markdown 預覽：並排檢視、同步捲動、與主題一致的程式碼突顯
- **1.0.2** 不在專案視窗時，⌘P 快速打開會搜尋已打開的標籤頁
- **1.0.1** 標準 macOS 快速鍵：新增標籤頁、新增視窗、全部儲存、列印、按子詞移動等
- **1.0.0** 第一個穩定版

## 從原始碼建置

```sh
# 建置
xcodebuild -project FlaxEditor.xcodeproj -scheme FlaxEditor -configuration Debug SYMROOT="$PWD/build" build

# 編輯器核心的單元測試（不需要 Xcode 建置）
cd Packages/EditorCore && swift test

# 檢查每條介面文字在每種支援的語言裡都有翻譯
scripts/check-localizations.py
```

專案使用與檔案夾同步的群組，新增原始檔不需修改專案。介面文字位於 String Catalog `FlaxEditor/Localizable.xcstrings`（開發語言：英文）。

| 路徑 | 內容 |
| --- | --- |
| `FlaxEditor/App` | App 代理、主選單、指令面板（純程式碼，沒有 storyboard） |
| `FlaxEditor/Document` | NSDocument 和單一檔案視窗 |
| `FlaxEditor/Editor` | 文字視圖、行號欄與摺疊、狀態列、語法突顯、Markdown 預覽和 PDF 輸出 |
| `FlaxEditor/Find` | 尋找與取代視窗、全部尋找結果、正規表示式參考、多重取代面板 |
| `FlaxEditor/Project` | 專案視窗：檔案樹、標籤頁、快速打開、檔案夾搜尋 |
| `FlaxEditor/Settings` | 設定視窗和各個面板 |
| `Packages/EditorCore` | 與介面無關的 Swift 套件，含單元測試：語法定義和 tree-sitter 查詢、主題、行操作、多游標、程式碼片段、補齊、多重取代、文字轉換、Markdown 轉 HTML |
| `design/` | App 圖示原圖及其產生腳本 |

## 授權

FlaxEditor 以 [MIT 授權](LICENSE) 發布。內建主題改編自其他專案；tree-sitter、SwiftTreeSitter、各語言語法、swift-markdown 和 cmark-gfm 依其 MIT、BSD 和 Apache 2.0 授權使用，詳見 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
