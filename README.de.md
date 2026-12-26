<p align="center">
  <img src="design/AppIcon-1024.png" width="144" alt="FlaxEditor">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">
  Ein kleiner, schneller, nativer Texteditor für macOS.<br>
  Gemacht für Notizen, Markdown und reinen Text, und jeder Befehl nur einen Tastendruck entfernt.
</p>

<p align="center">
  <a href="https://github.com/pokoblin/FlaxEditor/releases/latest"><b>Laden</b></a>
  &nbsp;·&nbsp; <a href="#funktionen">Funktionen</a>
  &nbsp;·&nbsp; <a href="#tastaturkurzbefehle">Tastaturkurzbefehle</a>
  &nbsp;·&nbsp; <a href="#aus-dem-quellcode-bauen">Bauen</a>
</p>

<p align="center">
  <sub><a href="README.md">English</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.zh-TW.md">繁體中文</a> · <a href="README.ko.md">한국어</a> · <a href="README.fr.md">Français</a> · <b>Deutsch</b> · <a href="README.es.md">Español</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.ru.md">Русский</a></sub>
</p>

<p align="center">
  <img src="docs/screenshots/bloom-dark.png" width="980" alt="Eine Reisenotiz in Markdown neben ihrer Live-Vorschau im Theme Flax Bloom Dark">
</p>

<h3 align="center">Markdown schreiben, die Seite sehen</h3>

<p align="center">
  Die Vorschau folgt beim Tippen und scrollt mit.<br>
  Tabellen, Aufgabenlisten, Mermaid-Diagramme und Formeln sind eingebaut, und alles lässt sich als PDF exportieren.
</p>

<p align="center">
  <img src="docs/screenshots/bloom-light.png" width="980" alt="Ein Reiseplan als reiner Text mit fünf Cursorn, einer auf jedem „to confirm“, im Theme Flax Bloom Light">
</p>

<h3 align="center">Überall auf einmal ändern</h3>

<p align="center">
  Setze einen Cursor auf jedes Vorkommen oder ziehe eine Spalte auf und tippe nur einmal.<br>
  Ganze Textblöcke sortieren, aufräumen und umwandeln: alles im Menü „Text“.
</p>

## Funktionen

<table>
  <tr>
    <td width="50%" valign="top">
      <b>Bearbeiten</b><br>
      Mehrere Cursor, Spaltenauswahl, Snippets, Wortvervollständigung, Code-Faltung und Absätze, die auf eine feste Breite umbrochen werden.
    </td>
    <td width="50%" valign="top">
      <b>Suchen und ersetzen</b><br>
      Reguläre Ausdrücke mit benannten Gruppen und Umwandlung der Groß-/Kleinschreibung, im Dokument, in allen offenen Dateien oder im ganzen Ordner.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Textwerkzeuge</b><br>
      Zeilen sortieren, filtern, nummerieren und Duplikate entfernen. Unicode-Formen, URL, Base64, HTML-Entitäten, JSON und XML umwandeln.
    </td>
    <td valign="top">
      <b>Ordner und Tabs</b><br>
      Dateibaum, schnelles Öffnen, Gliederung und geteilter Editor, auf Wunsch mit Markierungen für Git-Änderungen.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Jederzeit beenden</b><br>
      ⌘Q fragt nie nach dem Sichern. Beim nächsten Start sind alle Fenster, Tabs und ungesicherten Änderungen wieder da.
    </td>
    <td valign="top">
      <b>Jede Datei</b><br>
      39 Sprachen mit Hervorhebung, Erkennung ostasiatischer Kodierungen, Unterstützung für <code>.editorconfig</code> und große Dateien, die flüssig bleiben.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Dein Aussehen</b><br>
      Flax Bloom folgt dem hellen und dunklen Modus des Systems. Wähle aus 20 Themes oder schreibe dein eigenes in JSON.
    </td>
    <td valign="top">
      <b>Auf dem Mac zu Hause</b><br>
      Reines AppKit, Oberfläche in 11 Sprachen, optionale Synchronisierung über iCloud Drive und der Befehl <code>flax</code> fürs Terminal.
    </td>
  </tr>
</table>

## Installation

Lade das DMG der [neuesten Version](https://github.com/pokoblin/FlaxEditor/releases/latest) und ziehe FlaxEditor in den Ordner „Programme“. Erfordert macOS 13 oder neuer, auf Apple-Chips oder Intel.

## Tastaturkurzbefehle

<table>
  <tr>
    <td width="15%" align="right">⇧⌘P</td>
    <td width="35%">Befehlspalette</td>
    <td width="15%" align="right">⌘D</td>
    <td width="35%">Nächstes Vorkommen auswählen</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘P</td>
    <td width="35%">Schnell öffnen</td>
    <td width="15%" align="right">⌃⌘G</td>
    <td width="35%">Alle Vorkommen auswählen</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘F</td>
    <td width="35%">Suchen</td>
    <td width="15%" align="right">⌥ Ziehen</td>
    <td width="35%">Spaltenauswahl</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌥⌘F</td>
    <td width="35%">Suchen und ersetzen</td>
    <td width="15%" align="right">⌥⌘↑ / ⌥⌘↓</td>
    <td width="35%">Zeilen bewegen</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘F</td>
    <td width="35%">Im Ordner suchen</td>
    <td width="15%" align="right">⌃Q</td>
    <td width="35%">Absatz neu umbrechen</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘V</td>
    <td width="35%">Markdown-Vorschau</td>
    <td width="15%" align="right">⇧⌘T</td>
    <td width="35%">Geschlossenen Tab wieder öffnen</td>
  </tr>
</table>

Die Befehlspalette zeigt jeden Befehl mit seinem Kurzbefehl. Ändern kannst du sie unter **Einstellungen › Kurzbefehle**.

## Aus dem Quellcode bauen

Mit Xcode 16 oder neuer:

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

Das Skript baut eine Release-Version, installiert sie in `/Applications` und öffnet sie. Der von der Oberfläche unabhängige Kern ist ein Swift-Paket mit eigenen Tests: `cd Packages/EditorCore && swift test`.

## Lizenz

[MIT](LICENSE). Enthaltene Themes, Grammatiken und Bibliotheken stehen in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
