<p align="center">
  <img src="design/AppIcon-1024.png" width="144" alt="FlaxEditor icon">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">
  A small, fast, native text editor for macOS.<br>
  Made for notes, Markdown and plain text, with every command a keystroke away.
</p>

<p align="center">
  <a href="https://github.com/pokoblin/FlaxEditor/releases/latest"><b>Download</b></a>
  &nbsp;·&nbsp; <a href="#features">Features</a>
  &nbsp;·&nbsp; <a href="#shortcuts">Shortcuts</a>
  &nbsp;·&nbsp; <a href="#build-from-source">Build</a>
</p>

<p align="center">
  <sub><b>English</b> · <a href="README.ja.md">日本語</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.zh-TW.md">繁體中文</a> · <a href="README.ko.md">한국어</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.es.md">Español</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.ru.md">Русский</a></sub>
</p>

<p align="center">
  <img src="docs/screenshots/bloom-dark.png" width="980" alt="A Markdown travel note beside its live preview, in the Flax Bloom Dark theme">
</p>

<h3 align="center">Write Markdown, see the page</h3>

<p align="center">
  The preview follows as you type and scrolls with you.<br>
  Tables, task lists, Mermaid diagrams and math are built in, and it all exports to PDF.
</p>

<p align="center">
  <img src="docs/screenshots/bloom-light.png" width="980" alt="A plain text itinerary with five cursors, one on every “to confirm”, in the Flax Bloom Light theme">
</p>

<h3 align="center">Change it everywhere at once</h3>

<p align="center">
  Put a cursor on every match, or drag out a column, and type once.<br>
  Sort, clean up and convert whole blocks of text from the Text menu.
</p>

## Features

<table>
  <tr>
    <td width="50%" valign="top">
      <b>Editing</b><br>
      Multiple cursors, column selection, snippets, word completion, code folding, and paragraphs that reflow to a set width.
    </td>
    <td width="50%" valign="top">
      <b>Find and replace</b><br>
      Regular expressions with named groups and case conversion, across the document, all open files or a whole folder.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Text tools</b><br>
      Sort, filter, number and deduplicate lines. Convert Unicode forms, URL, Base64, HTML entities, JSON and XML.
    </td>
    <td valign="top">
      <b>Folders and tabs</b><br>
      File tree, Quick Open, outline and split editor, with optional Git change markers.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Quit any time</b><br>
      ⌘Q never asks to save. The next launch brings back every window, tab and unsaved change.
    </td>
    <td valign="top">
      <b>Any file</b><br>
      39 languages highlighted, East Asian encodings detected, <code>.editorconfig</code> followed, and large files that stay responsive.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Your look</b><br>
      Flax Bloom follows the system in light and dark. Choose from 20 themes or write your own in JSON.
    </td>
    <td valign="top">
      <b>At home on the Mac</b><br>
      Pure AppKit, 11 interface languages, optional iCloud Drive sync, and a <code>flax</code> command for the terminal.
    </td>
  </tr>
</table>

## Install

Download the DMG from the [latest release](https://github.com/pokoblin/FlaxEditor/releases/latest) and drag FlaxEditor to Applications. Requires macOS 13 or later, on Apple silicon or Intel.

## Shortcuts

<table>
  <tr>
    <td width="15%" align="right">⇧⌘P</td>
    <td width="35%">Command Palette</td>
    <td width="15%" align="right">⌘D</td>
    <td width="35%">Select Next Occurrence</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘P</td>
    <td width="35%">Quick Open</td>
    <td width="15%" align="right">⌃⌘G</td>
    <td width="35%">Select All Occurrences</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘F</td>
    <td width="35%">Find</td>
    <td width="15%" align="right">⌥ drag</td>
    <td width="35%">Column Selection</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌥⌘F</td>
    <td width="35%">Find and Replace</td>
    <td width="15%" align="right">⌥⌘↑ / ⌥⌘↓</td>
    <td width="35%">Move Lines</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘F</td>
    <td width="35%">Find in Folder</td>
    <td width="15%" align="right">⌃Q</td>
    <td width="35%">Reflow Paragraph</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘V</td>
    <td width="35%">Markdown Preview</td>
    <td width="15%" align="right">⇧⌘T</td>
    <td width="35%">Reopen Closed Tab</td>
  </tr>
</table>

The Command Palette lists every command with its shortcut. Change any of them in **Settings › Shortcuts**.

## Build from source

With Xcode 16 or later:

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

This builds a Release version, installs it in `/Applications` and opens it. The UI-independent core is a Swift package with its own tests: `cd Packages/EditorCore && swift test`.

## License

[MIT](LICENSE). Bundled themes, grammars and libraries are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
