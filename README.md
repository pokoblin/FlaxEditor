<p align="center">
  <img src="design/AppIcon-1024.png" width="128" alt="FlaxEditor icon">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">
  A lightweight, native text editor for macOS, built with AppKit and TextKit&nbsp;1.<br>
  English · 日本語 · 简体中文 · 繁體中文 · 한국어 · Français · Deutsch · Español · Italiano · Português (Brasil) · Русский
</p>

<p align="center">English · <a href="README.zh-CN.md">简体中文</a></p>

![Project window with file tree, tabs and syntax highlighting](docs/screenshots/project-window.png)

FlaxEditor is a small, fast editor for code and plain text. It opens single files or whole folders, highlights 21 languages (15 of them with tree-sitter), and keeps everything a keystroke away through a command palette — without Electron, plugins or background services.

## Features

**Editing**
- Multiple cursors and column selection: ⌘D next occurrence, ⌃⌘G all occurrences, ⌃⇧↑/↓ add a cursor above/below, ⌥-drag for a rectangular selection
- Bracket matching and auto-closing pairs, language-aware smart indentation, code folding
- Highlights other instances of the selected word
- Word completion from the document, language keywords, other open tabs and snippets
- Snippets with Tab-stops and mirrored placeholders
- Line operations: sort (also by pattern or length), remove duplicates, count duplicates, reverse, shuffle, move, join, filter, change case, number lines, add a prefix/suffix
- Text › Transform: fullwidth ↔ halfwidth, Unicode normalization (NFC, NFD, NFKC, NFKD, NFKC Casefold), URL and Base64 encode/decode, format or minify JSON, indentation to spaces/tabs, merge blank lines
- Wrap the selection in quotes, brackets or any custom pair
- Filter the selection through any shell command (⌥⌘|)

**Syntax highlighting**
- tree-sitter for Swift, Python, JavaScript, TypeScript/TSX, JSON, Go, Rust, C, C++, Bash, Markdown, HTML, CSS and YAML: incremental parsing on every edit, only the visible area is queried, embedded languages in Markdown code blocks and HTML `<script>`/`<style>`
- Regular-expression definitions for the rest, for very large files, and whenever tree-sitter is turned off in **Settings › Syntax**
- Themes color functions, properties, constants, operators and punctuation separately

**Markdown preview**
- ⇧⌘V cycles Markdown files through editor only, editor and preview side by side, and preview only (also in the status bar and View › Markdown Preview)
- Rendered with swift-markdown (GitHub tables, task lists, strikethrough, alerts, bare links); code blocks use the same tree-sitter highlighting and theme colors as the editor, and the page follows the theme's light or dark colors
- Updates 200 ms after typing stops, replacing only the changed blocks; the editor and the preview scroll together by source line
- No page scripts; remote images stay off until Settings › Editor › Markdown Preview turns them on; local images by relative path show up; web links open in the browser, links to other `.md` files open in the editor
- A toolbar above the preview picks the body and code fonts and zooms the text (⌘+ / ⌘− / ⌘0 also work while the preview has focus)
- File › Export as PDF… (also on the preview toolbar and in its context menu): paginated to the Page Setup paper size in light colors, using the preview's fonts with the text size scaled by its zoom (100% = 11 pt), bookmarks for headings, page numbers and clickable links; saved next to the document by default

**Projects**
- Open a folder: file tree that follows changes on disk, quick open (⌘P), search across the folder (⇧⌘F), including unsaved edits
- Tabs with preview mode, most-recently-used switching (⌃Tab) and per-project session restore
- Quit with ⌘Q at any time without save prompts: the next launch restores every window, tab, cursor and scroll position, sidebar state, and the contents of untitled documents and unsaved changes (Settings › General › On launch: Restore previous windows, the default)
- Outline of the current file in the sidebar, Go to Symbol (⌃6)

**Find & Replace**
- Regular expressions with `$1` capture groups, case and whole-word options, live match count, search within the selection
- Find All lists every match with its line and context; Select All turns the matches into multiple cursors
- Multiple Replace (⌥⇧⌘F): ordered rule lists with regex, case and whole-word options per rule, a per-rule match preview and errors marked in red; replace in the selection or the whole document as one undo step; named rule sets can be imported, exported and are included in the settings export
- Go to Line (⌘L) accepts `line` or `line:column`

**Look & feel**
- 16 built-in themes (One Dark, Dracula, Nord, Tokyo Night, GitHub, Solarized, Catppuccin…), custom JSON themes, light/dark pairs that follow the system
- Optional word count in the status bar (characters, words, lines or bytes; selection when there is one)
- Line numbers, current-line highlight, invisible characters, indent guides, adjustable font weight and line height
- Encoding and line-ending detection (UTF-8, UTF-16, GB18030, Big5, Shift_JIS, EUC-KR…) with one-click conversion in the status bar
- Large files stay responsive: incremental line index, background tokenizing, visible-range highlighting

**Settings**
- General, Editor, Appearance, Syntax and Shortcuts panes; every change applies immediately
- Remap any menu command; export, import or reset all settings
- Interface language: Match System, English, Japanese, Simplified Chinese, Traditional Chinese, Korean, French, German, Spanish, Italian, Portuguese (Brazil) or Russian

## Screenshots

| Find & Replace with regular expressions | Command palette |
| --- | --- |
| ![Find and replace](docs/screenshots/find-replace.png) | ![Command palette](docs/screenshots/command-palette.png) |
| **Multiple cursors** | **Light theme** |
| ![Multiple cursors](docs/screenshots/multi-cursor.png) | ![Light theme](docs/screenshots/light-theme.png) |
| **Multiple Replace** | **Find All** |
| ![Multiple Replace](docs/screenshots/multiple-replace.png) | ![Find All](docs/screenshots/find-all.png) |

Text › Transform: halfwidth conversion and JSON formatting

![Halfwidth and Format JSON](docs/screenshots/transforms.png)

<p align="center"><img src="docs/screenshots/settings.png" width="560" alt="Appearance settings"></p>

Regular expressions (left) and tree-sitter (right):

![Swift: regex vs tree-sitter](docs/screenshots/tree-sitter-swift.png)
![Markdown: regex vs tree-sitter](docs/screenshots/tree-sitter-markdown.png)

More: [TypeScript](docs/screenshots/tree-sitter-typescript.png) · [Rust](docs/screenshots/tree-sitter-rust.png)

## Install

Requires macOS 13 or later and Xcode 16 or later to build.

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

`scripts/install.sh` builds a Release version, installs it to `/Applications` (or `~/Applications` if that isn't writable), registers it with Launch Services and opens it. A running FlaxEditor is asked to quit first; the script stops if it doesn't. Pass `--no-launch` to skip opening the app.

## Build and test

```sh
# Build
xcodebuild -project FlaxEditor.xcodeproj -scheme FlaxEditor -configuration Debug SYMROOT="$PWD/build" build

# Unit tests for the editor core (no Xcode build needed)
cd Packages/EditorCore && swift test

# Check that every interface string has a translation in every supported language
scripts/check-localizations.py
```

The project uses folder-synchronized groups, so new source files need no project changes. UI strings live in the String Catalog `FlaxEditor/Localizable.xcstrings` (development language: English).

### Layout

| Path | Contents |
| --- | --- |
| `FlaxEditor/App` | App delegate, main menu, command palette (code only, no storyboards) |
| `FlaxEditor/Document` | NSDocument and single-file windows |
| `FlaxEditor/Editor` | Text view (multiple cursors, snippets, brackets), gutter and folding, status bar, highlighting |
| `FlaxEditor/Find` | Find & replace bar, Find All results, Multiple Replace panel |
| `FlaxEditor/Project` | Project window: file tree, tabs, quick open, folder search |
| `FlaxEditor/Settings` | Settings window and panes |
| `Packages/EditorCore/Sources/EditorCore/TreeSitter` | Highlight and injection queries for the tree-sitter grammars |
| `Packages/EditorCore` | UI-independent Swift package (Foundation, SwiftTreeSitter and swift-markdown) with unit tests: line operations, fuzzy matching, syntax definitions, regex tokenizer and tree-sitter highlighting, outline, line index, snippets, completion, multiple replace, text transforms, settings archive, Markdown to HTML |
| `design/` | App icon master image and its Python generator (see `design/README.md`) |

## Keyboard shortcuts

| | |
| --- | --- |
| ⇧⌘P | Command Palette |
| ⌘P | Quick Open: files in the folder; outside a project window, the open tabs |
| ⌥⌘O | Open Folder |
| ⌘T / ⇧⌘N | New Tab / New Window |
| ⌥⌘S | Save All |
| ⌥⌘P | Print |
| ⇧⌘F | Find in Folder |
| ⌘F / ⌥⌘F | Find / Find and Replace |
| ⌘G / ⇧⌘G | Find Next / Previous |
| ⌘E / ⇧⌘E | Use Selection for Find / Replace |
| ⌘J | Jump to Selection |
| ⌥⌘G / ⌥⇧⌘G | Find All / Select All Matches |
| ⌥⇧⌘F | Multiple Replace |
| ⌘L | Go to Line |
| ⌃6 | Go to Symbol |
| ⌘D | Select Next Occurrence |
| ⌃⌘G | Select All Occurrences |
| ⌃⇧↑ / ⌃⇧↓ | Add Cursor Above / Below |
| ⇧⌘L | Split Selection into Lines |
| ⌘/ | Toggle Comment |
| ⌘] / ⌘[ | Indent / Outdent |
| ⌥⌘↑ / ⌥⌘↓, ⌥⌘[ / ⌥⌘] | Move Lines Up / Down |
| ⇧⌘D / ⇧⌘K | Duplicate / Delete Lines |
| ⌃⌘J | Join Lines |
| ⌃M | Jump to Matching Bracket |
| ⌃⌥← / ⌃⌥→ | Previous / Next Subword (add ⇧ to select) |
| ⌥⌘← / ⌥⌘→ | Fold / Unfold |
| ⌥⌘\| | Filter Through Shell Command |
| ⌘} / ⌘{ | Next / Previous Tab |
| ⌘1 … ⌘9 | Go to Tab (⌘9: last) |
| ⌃Tab | Switch to Recently Used Tab |
| ⇧⌘T | Reopen Closed Tab |
| ⇧⌘\\ | Show All Tabs (standalone windows) |
| ⌘+ / ⌘- / ⌘0 | Zoom In / Out / Actual Size |
| ⌥Esc | Complete Word |
| ⌃⌘S | Show / Hide Sidebar |
| ⇧⌘V | Toggle Markdown Preview (editor → split → preview) |

Every shortcut can be changed in **Settings › Shortcuts**.

Open Folder is ⌥⌘O since 1.0.1; Quick Open also answers to Xcode's ⇧⌘O.

## 1.4.0

Seven more interface languages: Korean, French, German, Spanish, Italian, Portuguese (Brazil) and Russian. Choose one in **Settings › General › Language**, or keep Match System.

## 1.3.0

Preview toolbar: choose the body and code fonts and zoom the preview text. PDF export follows these settings, so the save panel no longer has font options.

## 1.2.0

Export Markdown as PDF from the File menu or the preview: paginated, light colors, custom fonts and size, heading bookmarks and page numbers.

## 1.1.0

Markdown preview: a WebKit pane beside the editor with three modes (⇧⌘V), tree-sitter highlighted code blocks in the editor's theme, incremental updates and two-way scroll sync. Scripts never run in the preview, and remote images load only when enabled.

## 1.0.0

FlaxEditor 1.0.0 is the first stable release. It brings together everything built since 0.1: single files and project folders with a file tree, tabs and quick open; regex and tree-sitter highlighting for 21 languages; multiple cursors, snippets, folding and word completion; find in folder, Find All and Multiple Replace; line operations and text transforms from the command palette; themes, custom syntaxes and shortcuts; a UI in four languages; and full session restore on quit.

## Roadmap

- [x] 0.1 — Documents, line numbers, encodings and line endings, find & replace, themes
- [x] 0.2 — Folders: file tree, quick open, find in folder
- [x] 0.3 — Line operations and command palette
- [x] 0.4 — Syntax highlighting for 21 languages, comments and indentation
- [x] 0.5 — Large-file performance, shell filters, outline
- [x] 0.6 — Multiple cursors, column selection, snippets
- [x] 0.7 — Bracket matching, auto-closing pairs, smart indentation, code folding
- [x] 0.8 — Tabs with preview mode and session restore
- [x] 0.9 — Settings window, custom themes and syntaxes, invisibles, line height
- [x] 0.10 — Word completion
- [x] 0.11 — Indent guides, custom shortcuts, settings import/export, highlight selection instances
- [x] 0.12 — Localization (English, Japanese, Simplified and Traditional Chinese), app icon, MIT license
- [x] 0.13 — tree-sitter highlighting for 15 languages
- [x] 0.14 — Multiple Replace, Find All, text transforms, Go to Line, word count
- [x] 0.14.1 — Quit without prompts and restore everything on the next launch
- [x] 0.14.2 — New app icon (A2 Graphite)
- [x] 1.0.0 — First stable release
- [x] 1.0.1 — Standard macOS shortcuts: New Tab, New Window, Save All, Print, Jump to Selection, subword movement and more
- [x] 1.0.2 — ⌘P Quick Open searches the open tabs outside project windows; Print moves to ⌥⌘P
- [x] 1.1.0 — Markdown preview with split view, synchronized scrolling and theme-matched code highlighting
- [x] 1.2.0 — Export Markdown as PDF with heading bookmarks, page numbers and custom fonts
- [x] 1.3.0 — Preview toolbar for fonts and zoom; PDF export follows it
- [x] 1.4.0 — Korean, French, German, Spanish, Italian, Portuguese (Brazil) and Russian interface
- [ ] Split editors

## License

FlaxEditor is released under the [MIT License](LICENSE). Bundled themes are adapted from other projects, and tree-sitter, SwiftTreeSitter, the language grammars, swift-markdown and cmark-gfm are used under their MIT, BSD and Apache 2.0 licenses; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
