<p align="center">
  <img src="design/AppIcon-1024.png" width="128" alt="FlaxEditor icon">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">A lightweight, native text editor for macOS, built with AppKit.</p>

<p align="center">
  <b>English</b> · <a href="README.ja.md">日本語</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.zh-TW.md">繁體中文</a> · <a href="README.ko.md">한국어</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.es.md">Español</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.ru.md">Русский</a>
</p>

![Project window in the Tokyo Night theme: file tree, tabs and tree-sitter highlighting of a Swift file](docs/screenshots/project.png)

FlaxEditor is a small, fast editor for code and plain text. It opens single files or whole folders, highlights 39 languages (16 of them with tree-sitter), previews Markdown and exports it as PDF, and keeps every command a keystroke away. No Electron, no plugins, no background services.

## Highlights

- **Native and light.** Pure AppKit and TextKit, and responsive even on very large files.
- **tree-sitter highlighting** for 15 languages, with incremental parsing on every edit.
- **Multiple cursors** and column selection, snippets, word completion, code folding.
- **Markdown preview** side by side with the editor, scroll sync, and PDF export.
- **Projects**: file tree, tabs, ⌘P Quick Open, search across the folder, outline.
- **Find and Replace window**: regular expressions with named groups and case conversion, across all open documents, with results grouped by file.
- **Batch text tools**: Multiple Replace, line operations and text transforms.
- **Quit any time.** ⌘Q never asks to save; the next launch restores every window, tab and unsaved change.
- **20 themes**, custom JSON themes, and an interface in 11 languages.

## Features

### Editing

![Five cursors, one on every occurrence of a word](docs/screenshots/multi-cursor.png)

- Multiple cursors: ⌘D selects the next occurrence, ⌃⌘G all occurrences, ⌃⇧↑ / ⌃⇧↓ add a cursor above or below, ⌥-drag makes a column selection, ⇧⌘L splits a selection into lines
- Bracket matching, auto-closing pairs, language-aware smart indentation and code folding
- Expand / shrink the selection by syntax (⌃⇧⌘→ / ⌃⇧⌘←): word, string, brackets, statement, function, with every cursor
- Typing a quote or bracket wraps the selection; in Markdown also * _ ~
- Sticky scroll keeps the enclosing function, type or heading at the top; click it to jump there
- Reflow Paragraph (⌃Q) rewraps to a set width, keeping comment markers, quotes and list indentation
- Return continues Markdown lists: bullets, numbers (renumbering what follows) and task boxes; on an empty item it ends the list
- Highlights other instances of the selected word
- Word completion from the document, language keywords, other open tabs and snippets
- Snippets with tab stops and mirrored placeholders; add your own as JSON
- Move, duplicate, delete and join lines, toggle comments, move by subword
- Filter the selection through any shell command (⌥⌘|)
- Format with your own command per language (such as `prettier --stdin-filepath {file}`), on ⌘S or with **Text › Format Now**: only the lines that change are replaced, so cursors and folds stay put (**Settings › Files**)

### Syntax highlighting

- tree-sitter for Swift, Python, JavaScript, TypeScript / TSX, JSON, Go, Rust, C, C++, Bash, Markdown, HTML, CSS and YAML: incremental parsing on every edit, only the visible area is queried, and embedded languages are colored in Markdown code blocks and in HTML `<script>` / `<style>`; the outline and code folding follow the syntax tree too
- Regular-expression definitions for the other languages (Java, Kotlin, Objective-C, SQL, XML, Dockerfile, Makefile, C#, PHP, Ruby, Lua, TOML, LaTeX…), for very large files, and whenever tree-sitter is turned off in **Settings › Syntax**
- Add or override languages with your own JSON syntax definitions and map extensions to them

### Markdown preview and PDF export

![A README beside its live preview, with a table, a Mermaid diagram, math and a task list](docs/screenshots/markdown-preview.png)

- ⇧⌘V cycles a Markdown file through editor only, editor and preview side by side, and preview only
- GitHub-flavored Markdown: tables, task lists, strikethrough, alerts and bare links; code blocks use the editor's tree-sitter highlighting and theme colors
- Updates as you type, replacing only the blocks that changed; the editor and the preview scroll together
- Safe by default: no page scripts, and remote images stay off until you turn them on; local images and links to other `.md` files work
- A toolbar picks the body and code fonts and zooms the text
- **File › Export as PDF…** paginates to your paper size with heading bookmarks, page numbers and clickable links
- Paste or drop an image into a Markdown file: it is saved in an `assets` folder next to the document and linked with a relative path

### Projects and tabs

- Open a folder, or drop one onto an editor window, to get a file tree that follows changes on disk, an outline of the current file and search across the folder (⇧⌘F), including unsaved edits
- Create, rename and move files and folders to the Trash right in the file tree; open tabs follow a rename
- ⌘P Quick Open finds files by fuzzy match; outside a project window it searches the open tabs
- Tabs with preview mode, most-recently-used switching (⌃Tab) and reopening closed tabs (⇧⌘T)
- Each project remembers its tabs and cursor positions
- **View › Split Editor**: a second pane beside (⌘\) or below (⌥⌘\), on the same file or another; tabs and the file tree offer Open in Split

### Command palette

- ⇧⌘P lists every menu command with its shortcut; type a few letters to run any of them
- Go to Symbol (⌃6) and Go to Line (⌘L, also `line:column`)

### Find and replace

![Find and Replace window searching all open documents, with Find All results grouped by file](docs/screenshots/find-replace.png)

- A floating Find and Replace window (⌘F, ⌥⌘F) with multi-line fields, find and replace history, and a live match count as you type
- Search the current document, the selection, or every open document
- Regular expressions with named groups; the replacement takes `$1`, `${name}`, `\U` `\L` `\E` and `\u` `\l` for case conversion; an Insert Regex menu and a built-in syntax reference in your language
- Find All (⌥⌘G) lists every match grouped by document; click or use ↑↓ to jump, and ⌘↩ replaces only the selected result; Select All Matches turns them into multiple cursors
- Multiple Replace (⌥⇧⌘F) runs an ordered list of rules in one undo step, shows matches per rule and marks invalid patterns; save rule sets by name, import and export them

### Text tools

- Lines: sort (also by pattern or length), remove or count duplicates, reverse, shuffle, filter, change case, number lines, add a prefix or suffix
- Text › Transform: fullwidth ↔ halfwidth, Unicode normalization (NFC, NFD, NFKC, NFKD, NFKC Casefold), URL and Base64 encode / decode, HTML entities and JSON string escapes, format or minify JSON and XML, indentation to spaces or tabs, merge blank lines
- Wrap the selection in quotes, brackets or any custom pair
- Optional word count in the status bar: characters, words, lines or bytes, for the selection when there is one

### Files and sessions

- Detects encodings and line endings (UTF-8, UTF-16, GB18030, Big5, Shift_JIS, EUC-KR…) and converts them from the status bar
- Follows `.editorconfig`: indentation, line endings, encoding for new files, trailing whitespace and the final newline, file by file; the status bar shows which file the rules come from
- Large files stay responsive: incremental line index, background tokenizing, highlighting only what is visible
- ⌘Q quits without save prompts; the next launch restores every window, tab, cursor and scroll position, the sidebar, untitled documents and unsaved changes
- **File › Version History…** compares the document with earlier versions macOS kept and restores one in a single undoable step; after a crash the next launch brings back unsaved edits
- `flax` command line tool: `flax .` opens a folder, `flax file:42` a file at a line, and `git config --global core.editor "flax --wait"` makes FlaxEditor Git's editor (install it in **Settings › General › Command Line Tool**)

### Look and settings

- 20 built-in themes (Flax Graphite, Flax Bloom, One Dark, Dracula, Monokai, Nord, Tokyo Night, Gruvbox, Catppuccin, Solarized, GitHub…), custom JSON themes, and separate light and dark themes that follow the system
- Line numbers with optional Git change markers (added, modified, deleted lines since the last commit), current-line highlight, invisible characters, indent guides, adjustable font weight and line height
- Every change in Settings applies immediately; remap any menu command; export, import or reset all settings
- Optional sync through iCloud Drive: settings, shortcuts and custom themes, syntaxes and snippets follow you to your other Macs, and new documents you close without saving land in **iCloud Drive › FlaxEditor › Drafts** instead of being thrown away (**Settings › General › iCloud Drive**)
- Interface in English, Japanese, Simplified Chinese, Traditional Chinese, Korean, French, German, Spanish, Italian, Portuguese (Brazil) and Russian, or Match System (**Settings › General › Language**)

## Performance

FlaxEditor against CotEditor 7.2.0 on a MacBook Pro (M4 Pro, 24 GB) with macOS 27.2.1, December 2026. Each value is the median of 5 runs (3 for the 50 MB files). Lower is better.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/benchmarks/performance-dark.svg">
  <img src="docs/benchmarks/performance-light.svg" alt="Settled time and memory when opening 1, 10 and 50 MB files" width="880">
</picture>

| Test | App | Window shown (ms) | Settled (s) | Memory (MB) |
| --- | --- | ---: | ---: | ---: |
| Launch without a file | FlaxEditor | 300 | 0.35 | 44 |
|  | CotEditor | 388 | 0.63 | 49 |
| 4 KB Swift | FlaxEditor | 360 | 1.10 | 76 |
|  | CotEditor | 938 | 1.98 | 87 |
| 1 MB Swift | FlaxEditor | 376 | 1.27 | 110 |
|  | CotEditor | 952 | 1.87 | 141 |
| 10 MB Swift | FlaxEditor | 447 | 1.83 | 237 |
|  | CotEditor | 1046 | 10.12 | 633 |
| 50 MB Swift | FlaxEditor | 687 | 7.44 | 509 |
|  | CotEditor | 1390 | 141.38 | 3143 |
| 1 MB plain text | FlaxEditor | 381 | 0.98 | 54 |
|  | CotEditor | 424 | 1.45 | 76 |
| 10 MB plain text | FlaxEditor | 405 | 0.97 | 75 |
|  | CotEditor | 498 | 1.51 | 187 |
| 50 MB plain text | FlaxEditor | 585 | 1.07 | 181 |
|  | CotEditor | 781 | 1.82 | 410 |

App size: FlaxEditor 22 MB, CotEditor 136 MB.

- **Window shown** is the time from the launch request until the document window is on screen. **Settled** runs until CPU use drops to idle, so it includes loading, layout and syntax highlighting. **Memory** is the physical footprint at that point, as in Activity Monitor.
- Every test starts the app fresh with default settings. The code files are FlaxEditor’s own Swift sources repeated to size; the plain text is generated prose.
- Above 3 million characters FlaxEditor highlights the text around the visible area as you scroll, and above 5 million it uses regex instead of tree-sitter. CotEditor highlights the whole file, which explains most of the gap on the 10 MB and 50 MB code files.
- To reproduce, run `benchmarks/run.sh`. It measures copies of both apps under their own bundle identifiers, so your settings and open documents are left alone. See [benchmarks/README.md](benchmarks/README.md) for the method.

## Install

Requires macOS 13 or later, and Xcode 16 or later to build.

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

`scripts/install.sh` builds a Release version, installs it to `/Applications` (or `~/Applications` if that isn't writable), registers it with Launch Services and opens it. A running FlaxEditor is asked to quit first. Pass `--no-launch` to skip opening the app.

## Keyboard shortcuts

| | |
| --- | --- |
| ⇧⌘P | Command Palette |
| ⌘P | Quick Open |
| ⌥⌘O | Open Folder |
| ⌘T / ⇧⌘N | New Tab / New Window |
| ⌥⌘S | Save All |
| ⇧⌘F | Find in Folder |
| ⌘F / ⌥⌘F | Find / Find and Replace |
| ⌘G / ⇧⌘G | Find Next / Previous |
| ⌘E / ⇧⌘E | Use Selection for Find / Replace |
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
| ⌥⌘↑ / ⌥⌘↓ | Move Lines Up / Down |
| ⇧⌘D / ⇧⌘K | Duplicate / Delete Lines |
| ⌃⌘J | Join Lines |
| ⌃⇧⌘→ / ⌃⇧⌘← | Expand / Shrink Selection |
| ⌃Q | Reflow Paragraph |
| ⌃M | Jump to Matching Bracket |
| ⌥⌘← / ⌥⌘→ | Fold / Unfold |
| ⌥⌘\| | Filter Through Shell Command |
| ⌥Esc | Complete Word |
| ⌘} / ⌘{ | Next / Previous Tab |
| ⌘1 … ⌘9 | Go to Tab (⌘9: last) |
| ⌃Tab | Switch to Recently Used Tab |
| ⇧⌘T | Reopen Closed Tab |
| ⌃⌘S | Show / Hide Sidebar |
| ⇧⌘V | Markdown Preview: editor → split → preview |
| ⌘+ / ⌘- / ⌘0 | Zoom In / Out / Actual Size |

Every shortcut can be changed in **Settings › Shortcuts**.

## What's new

- **1.7.0** A Find and Replace window that searches all open documents, with named groups and case conversion in replacements, history, and a built-in regular expression reference; drop a folder onto an editor window to open it as a project
- **1.6.0** Incremental syntax highlighting while typing, find in the background, and files changed by other apps reload automatically
- **1.5.0** Split editor, side-by-side diff, version history, iCloud Drive sync, sticky scroll, Mermaid and math in the Markdown preview
- **1.4.0** Seven more interface languages: Korean, French, German, Spanish, Italian, Portuguese (Brazil) and Russian
- **1.3.0** Preview toolbar for fonts and zoom; PDF export follows it
- **1.2.0** Export Markdown as PDF with heading bookmarks, page numbers and custom fonts
- **1.1.0** Markdown preview with split view, synchronized scrolling and theme-matched code highlighting
- **1.0.2** ⌘P Quick Open searches the open tabs outside project windows
- **1.0.1** Standard macOS shortcuts: New Tab, New Window, Save All, Print, subword movement and more
- **1.0.0** First stable release

## Build from source

```sh
# Build
xcodebuild -project FlaxEditor.xcodeproj -scheme FlaxEditor -configuration Debug SYMROOT="$PWD/build" build

# Unit tests for the editor core (no Xcode build needed)
cd Packages/EditorCore && swift test

# Check that every interface string has a translation in every supported language
scripts/check-localizations.py
```

The project uses folder-synchronized groups, so new source files need no project changes. Interface strings live in the String Catalog `FlaxEditor/Localizable.xcstrings` (development language: English).

| Path | Contents |
| --- | --- |
| `FlaxEditor/App` | App delegate, main menu, command palette (code only, no storyboards) |
| `FlaxEditor/Document` | NSDocument and single-file windows |
| `FlaxEditor/Editor` | Text view, gutter and folding, status bar, highlighting, Markdown preview and PDF export |
| `FlaxEditor/Find` | Find and Replace window, Find All results, regular expression reference, Multiple Replace panel |
| `FlaxEditor/Project` | Project window: file tree, tabs, Quick Open, folder search |
| `FlaxEditor/Settings` | Settings window and panes |
| `Packages/EditorCore` | UI-independent Swift package with unit tests: syntax definitions and tree-sitter queries, themes, line operations, multiple cursors, snippets, completion, Multiple Replace, text transforms, Markdown to HTML |
| `design/` | App icon master image and its generator |

## License

FlaxEditor is released under the [MIT License](LICENSE). Bundled themes are adapted from other projects, and tree-sitter, SwiftTreeSitter, the language grammars, swift-markdown and cmark-gfm are used under their MIT, BSD and Apache 2.0 licenses; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
