<p align="center">
  <img src="design/AppIcon-1024.png" width="128" alt="FlaxEditor-Symbol">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">Ein schlanker, nativer Texteditor für macOS, gebaut mit AppKit.</p>

<p align="center">
  <a href="README.md">English</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.zh-TW.md">繁體中文</a> · <a href="README.ko.md">한국어</a> · <a href="README.fr.md">Français</a> · <b>Deutsch</b> · <a href="README.es.md">Español</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.ru.md">Русский</a>
</p>

![Projektfenster im Theme Tokyo Night: Dateibaum, Tabs und tree-sitter-Hervorhebung einer Swift-Datei](docs/screenshots/project.png)

FlaxEditor ist ein kleiner, schneller Editor für Code und reinen Text. Er öffnet einzelne Dateien oder ganze Ordner, hebt 39 Sprachen hervor (16 davon mit tree-sitter), zeigt eine Markdown-Vorschau an und exportiert sie als PDF – und jeder Befehl ist nur einen Tastendruck entfernt. Kein Electron, keine Plug-ins, keine Hintergrunddienste.

## Auf einen Blick

- **Nativ und schlank.** Reines AppKit und TextKit, auch bei sehr großen Dateien flüssig.
- **tree-sitter-Hervorhebung** für 15 Sprachen, mit inkrementellem Parsen bei jeder Änderung.
- **Mehrere Cursor** und Spaltenauswahl, Snippets, Wortvervollständigung, Code-Faltung.
- **Markdown-Vorschau** neben dem Editor, synchrones Scrollen und PDF-Export.
- **Projekte**: Dateibaum, Tabs, Schnell öffnen mit ⌘P, Suche im Ordner, Gliederung.
- **Fenster „Suchen und Ersetzen“**: reguläre Ausdrücke mit benannten Gruppen und Groß-/Kleinschreibung beim Ersetzen, in allen geöffneten Dokumenten, Ergebnisse nach Datei gruppiert.
- **Stapelwerkzeuge für Text**: Mehrfach ersetzen, Zeilenbefehle und Textumwandlungen.
- **Jederzeit beenden.** ⌘Q fragt nie nach dem Sichern; beim nächsten Start sind alle Fenster, Tabs und ungesicherten Änderungen wieder da.
- **20 Themes**, eigene JSON-Themes und eine Oberfläche in 11 Sprachen.

## Funktionen

### Bearbeiten

![Fünf Cursor, einer auf jedem Vorkommen eines Worts](docs/screenshots/multi-cursor.png)

- Mehrere Cursor: ⌘D wählt das nächste Vorkommen, ⌃⌘G alle Vorkommen, ⌃⇧↑ / ⌃⇧↓ fügen einen Cursor darüber oder darunter hinzu, ⌥-Ziehen erstellt eine Spaltenauswahl, ⇧⌘L teilt die Auswahl in Zeilen auf
- Klammerpaare hervorheben, Paare automatisch schließen, sprachabhängiges intelligentes Einrücken und Code-Faltung
- Auswahl nach Syntax erweitern / verkleinern (⌃⇧⌘→ / ⌃⇧⌘←): Wort, String, Klammern, Anweisung, Funktion, für jeden Cursor
- Anführungszeichen oder Klammer umschließt die Auswahl; in Markdown auch * _ ~
- Fixierter Bildlauf hält die umgebende Funktion, den Typ oder die Überschrift oben; ein Klick springt dorthin
- Absatz neu umbrechen (⌃Q) auf eine feste Breite, mit Kommentarzeichen, Zitaten und Listeneinzug
- Der Zeilenschalter setzt Markdown-Listen fort: Aufzählungen, Nummerierungen (folgende Nummern werden angepasst) und Aufgabenlisten; bei einem leeren Eintrag endet die Liste
- Hebt weitere Vorkommen des ausgewählten Worts hervor
- Wortvervollständigung aus dem Dokument, den Schlüsselwörtern der Sprache, anderen offenen Tabs und Snippets
- Snippets mit Tabstopps und gespiegelten Platzhaltern; eigene Snippets als JSON
- Zeilen verschieben, duplizieren, löschen und verbinden, Kommentare umschalten, nach Teilwörtern bewegen
- Die Auswahl durch einen beliebigen Shell-Befehl filtern (⌥⌘|)
- Mit einem eigenen Befehl pro Sprache formatieren (etwa `prettier --stdin-filepath {file}`), beim Sichern mit ⌘S oder über **Text › Jetzt formatieren**: Nur geänderte Zeilen werden ersetzt, Cursor und Faltungen bleiben erhalten (**Einstellungen › Dateien**)

### Syntaxhervorhebung

- tree-sitter für Swift, Python, JavaScript, TypeScript / TSX, JSON, Go, Rust, C, C++, Bash, Markdown, HTML, CSS und YAML: inkrementelles Parsen bei jeder Änderung, nur der sichtbare Bereich wird abgefragt, und eingebettete Sprachen werden in Markdown-Codeblöcken sowie in HTML-`<script>` / `<style>` eingefärbt; auch Gliederung und Code-Faltung richten sich nach dem Syntaxbaum
- Definitionen mit regulären Ausdrücken für die übrigen Sprachen (Java, Kotlin, Objective-C, SQL, XML, Dockerfile, Makefile, C#, PHP, Ruby, Lua, TOML, LaTeX …), für sehr große Dateien und wenn tree-sitter in **Einstellungen › Syntax** ausgeschaltet ist
- Eigene JSON-Syntaxdefinitionen fügen Sprachen hinzu oder ersetzen sie; Dateiendungen lassen sich zuordnen

### Markdown-Vorschau und PDF-Export

![Eine README neben ihrer Live-Vorschau, mit Tabelle, Mermaid-Diagramm, Formel und Aufgabenliste](docs/screenshots/markdown-preview.png)

- ⇧⌘V schaltet eine Markdown-Datei zwischen nur Editor, Editor und Vorschau nebeneinander und nur Vorschau um
- Markdown im GitHub-Stil: Tabellen, Aufgabenlisten, Durchstreichen, Hinweisblöcke und nackte Links; Codeblöcke nutzen die tree-sitter-Hervorhebung und die Theme-Farben des Editors
- Aktualisiert sich beim Tippen und ersetzt nur geänderte Blöcke; Editor und Vorschau scrollen gemeinsam
- Standardmäßig sicher: keine Skripte in der Seite, entfernte Bilder bleiben aus, bis du sie einschaltest; lokale Bilder und Links zu anderen `.md`-Dateien funktionieren
- Eine Symbolleiste wählt die Schriften für Text und Code und zoomt den Text
- **Ablage › Als PDF exportieren …** paginiert auf dein Papierformat, mit Lesezeichen für Überschriften, Seitenzahlen und anklickbaren Links
- Füge ein Bild in eine Markdown-Datei ein oder ziehe es hinein: Es wird im Ordner `assets` neben dem Dokument gesichert und mit relativem Pfad verlinkt

### Projekte und Tabs

- Öffne einen Ordner und erhalte einen Dateibaum, der Änderungen auf der Festplatte folgt, eine Gliederung der aktuellen Datei und die Suche im Ordner (⇧⌘F), inklusive ungesicherter Änderungen
- Einen Ordner auf ein Editorfenster ziehen, um ihn als Projekt zu öffnen
- Dateien und Ordner direkt im Dateibaum anlegen, umbenennen und in den Papierkorb legen; offene Tabs folgen der Umbenennung
- Schnell öffnen mit ⌘P findet Dateien per unscharfer Suche; außerhalb eines Projektfensters durchsucht es die offenen Tabs
- Tabs mit Vorschaumodus, Wechsel nach zuletzt verwendet (⌃Tab) und Wiederöffnen geschlossener Tabs (⇧⌘T)
- Jedes Projekt merkt sich seine Tabs und Cursorpositionen
- **Darstellung › Editor teilen**: ein zweiter Bereich rechts (⌘\) oder unten (⌥⌘\), mit derselben oder einer anderen Datei; Tabs und Dateibaum bieten „In geteilter Ansicht öffnen“

### Befehlspalette

- ⇧⌘P listet alle Menübefehle mit ihren Kurzbefehlen; ein paar Buchstaben genügen, um jeden davon auszuführen
- Gehe zu Symbol (⌃6) und Gehe zu Zeile (⌘L, auch `Zeile:Spalte`)

### Suchen und Ersetzen

![Fenster „Suchen und Ersetzen“, das alle geöffneten Dokumente durchsucht, mit den Ergebnissen von „Alle suchen“ nach Datei gruppiert](docs/screenshots/find-replace.png)

- Ein schwebendes Fenster „Suchen und Ersetzen“ (⌘F, ⌥⌘F) mit mehrzeiligen Feldern, Verlauf für Suchen und Ersetzen und einer Trefferzahl, die sich beim Tippen aktualisiert
- Suche im aktuellen Dokument, in der Auswahl oder in allen geöffneten Dokumenten
- Reguläre Ausdrücke mit benannten Gruppen; der Ersetzungstext kennt `$1`, `${name}` sowie `\U` `\L` `\E` und `\u` `\l` für Groß-/Kleinschreibung; ein Menü „Regex einfügen“ und eine eingebaute Syntaxreferenz in Ihrer Sprache
- „Alle suchen“ (⌥⌘G) listet jeden Treffer nach Dokument gruppiert; per Klick oder ↑↓ springen, ⌘↩ ersetzt nur das ausgewählte Ergebnis; „Alle Treffer auswählen“ macht daraus mehrere Cursor
- Mehrfach ersetzen (⌥⇧⌘F) wendet eine geordnete Liste von Regeln in einem Widerrufschritt an, zeigt die Treffer pro Regel und markiert ungültige Muster; Regelsätze lassen sich benennen, importieren und exportieren

### Textwerkzeuge

- Zeilen: sortieren (auch nach Muster oder Länge), Duplikate entfernen oder zählen, umkehren, mischen, filtern, Groß-/Kleinschreibung ändern, nummerieren, Präfix oder Suffix hinzufügen
- Text › Umwandeln: Vollbreite ↔ Halbbreite, Unicode-Normalisierung (NFC, NFD, NFKC, NFKD, NFKC Casefold), URL- und Base64-Kodierung / -Dekodierung, HTML-Entitäten und JSON-String-Maskierung, JSON und XML formatieren oder minimieren, Einrückung in Leerzeichen oder Tabs, Leerzeilen zusammenfassen
- Die Auswahl in Anführungszeichen, Klammern oder ein beliebiges eigenes Paar einschließen
- Optionale Wortzählung in der Statusleiste: Zeichen, Wörter, Zeilen oder Bytes, bei einer Auswahl für die Auswahl

### Dateien und Sitzungen

- Erkennt Kodierungen und Zeilenenden (UTF-8, UTF-16, GB18030, Big5, Shift_JIS, EUC-KR …) und wandelt sie über die Statusleiste um
- Befolgt `.editorconfig`: Einrückung, Zeilenenden, Codierung neuer Dateien, Leerzeichen am Zeilenende und abschließender Zeilenumbruch, für jede Datei einzeln; die Statusleiste zeigt, aus welcher Datei die Regeln stammen
- Große Dateien bleiben flüssig: inkrementeller Zeilenindex, Tokenisierung im Hintergrund, Hervorhebung nur des sichtbaren Bereichs
- ⌘Q beendet ohne Sicherungsdialog; der nächste Start stellt alle Fenster, Tabs, Cursor- und Scrollpositionen, die Seitenleiste, unbenannte Dokumente und ungesicherte Änderungen wieder her
- **Ablage › Versionsverlauf …** vergleicht das Dokument mit früheren Versionen, die macOS aufbewahrt, und stellt eine in einem widerrufbaren Schritt wieder her; nach einem Absturz holt der nächste Start ungesicherte Änderungen zurück
- Befehlszeilenprogramm `flax`: `flax .` öffnet einen Ordner, `flax file:42` eine Datei an einer Zeile, und `git config --global core.editor "flax --wait"` macht FlaxEditor zum Editor von Git (Installation unter **Einstellungen › Allgemein › Befehlszeilenprogramm**)

### Darstellung und Einstellungen

- 20 integrierte Themes (Flax Graphite, Flax Bloom, One Dark, Dracula, Monokai, Nord, Tokyo Night, Gruvbox, Catppuccin, Solarized, GitHub …), eigene JSON-Themes und getrennte helle und dunkle Themes, die dem System folgen
- Zeilennummern mit optionalen Git-Änderungsmarkierungen (seit dem letzten Commit hinzugefügte, geänderte und gelöschte Zeilen), Hervorhebung der aktuellen Zeile, unsichtbare Zeichen, Einrückungshilfslinien, einstellbare Schriftstärke und Zeilenhöhe
- Jede Änderung in den Einstellungen wirkt sofort; jeder Menübefehl lässt sich neu belegen; alle Einstellungen exportieren, importieren oder zurücksetzen
- Optionale Synchronisierung über iCloud Drive: Einstellungen, Kurzbefehle sowie eigene Themes, Syntaxen und Snippets landen auch auf deinen anderen Macs, und neue Dokumente, die du ohne Sichern schließt, kommen nach **iCloud Drive › FlaxEditor › Drafts**, statt verloren zu gehen (**Einstellungen › Allgemein › iCloud Drive**)
- Oberfläche auf Englisch, Japanisch, Chinesisch (vereinfacht), Chinesisch (traditionell), Koreanisch, Französisch, Deutsch, Spanisch, Italienisch, Portugiesisch (Brasilien) und Russisch oder Wie System (**Einstellungen › Allgemein › Sprache**)

## Leistung

FlaxEditor im Vergleich mit CotEditor 7.2.0 auf einem MacBook Pro (M4 Pro, 24 GB) mit macOS 27.2.1, Dezember 2026. Jeder Wert ist der Median aus 5 Durchläufen (3 bei den 50‑MB-Dateien). Kleiner ist besser.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/benchmarks/performance-dark.svg">
  <img src="docs/benchmarks/performance-light.svg" alt="Zeit bis zur Ruhe und Speicher beim Öffnen von 1-, 10- und 50-MB-Dateien" width="880">
</picture>

| Test | App | Fenster sichtbar (ms) | Zur Ruhe gekommen (s) | Speicher (MB) |
| --- | --- | ---: | ---: | ---: |
| Start ohne Datei | FlaxEditor | 300 | 0.35 | 44 |
|  | CotEditor | 388 | 0.63 | 49 |
| 4 KB Swift | FlaxEditor | 360 | 1.10 | 76 |
|  | CotEditor | 938 | 1.98 | 87 |
| 1 MB Swift | FlaxEditor | 376 | 1.27 | 110 |
|  | CotEditor | 952 | 1.87 | 141 |
| 10 MB Swift | FlaxEditor | 447 | 1.83 | 237 |
|  | CotEditor | 1046 | 10.12 | 633 |
| 50 MB Swift | FlaxEditor | 687 | 7.44 | 509 |
|  | CotEditor | 1390 | 141.38 | 3143 |
| 1 MB Klartext | FlaxEditor | 381 | 0.98 | 54 |
|  | CotEditor | 424 | 1.45 | 76 |
| 10 MB Klartext | FlaxEditor | 405 | 0.97 | 75 |
|  | CotEditor | 498 | 1.51 | 187 |
| 50 MB Klartext | FlaxEditor | 585 | 1.07 | 181 |
|  | CotEditor | 781 | 1.82 | 410 |

App-Größe: FlaxEditor 22 MB, CotEditor 136 MB.

- **Fenster sichtbar** ist die Zeit von der Startanforderung bis zum Dokumentfenster auf dem Bildschirm. **Zur Ruhe gekommen** läuft, bis die CPU-Last auf Leerlauf fällt, und umfasst Laden, Layout und Syntaxhervorhebung. **Speicher** ist der physische Speicherbedarf in diesem Moment, wie in der Aktivitätsanzeige.
- Jeder Test startet die App neu mit Standardeinstellungen. Die Code-Dateien sind FlaxEditors eigene Swift-Quellen, bis zur Zielgröße wiederholt; der Klartext ist generierte Prosa.
- Ab 3 Millionen Zeichen hebt FlaxEditor beim Scrollen nur den Text um den sichtbaren Bereich hervor, ab 5 Millionen nutzt es reguläre Ausdrücke statt tree-sitter. CotEditor hebt die ganze Datei hervor; daher kommt der Großteil des Abstands bei den Code-Dateien mit 10 und 50 MB.
- Zum Nachmessen `benchmarks/run.sh` ausführen. Das Skript misst Kopien beider Apps mit eigenen Bundle-IDs, deine Einstellungen und offenen Dokumente bleiben unberührt. Die Methode steht in [benchmarks/README.md](benchmarks/README.md).

## Installation

Erfordert macOS 13 oder neuer und zum Bauen Xcode 16 oder neuer.

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

`scripts/install.sh` baut eine Release-Version, installiert sie in `/Applications` (oder `~/Applications`, falls nicht beschreibbar), registriert sie bei Launch Services und öffnet sie. Ein laufendes FlaxEditor wird zuerst zum Beenden aufgefordert. Mit `--no-launch` wird die App nicht geöffnet.

## Tastaturkurzbefehle

| | |
| --- | --- |
| ⇧⌘P | Befehlspalette |
| ⌘P | Schnell öffnen |
| ⌥⌘O | Ordner öffnen |
| ⌘T / ⇧⌘N | Neuer Tab / Neues Fenster |
| ⌥⌘S | Alle sichern |
| ⇧⌘F | Im Ordner suchen |
| ⌘F / ⌥⌘F | Suchen / Suchen und ersetzen |
| ⌘G / ⇧⌘G | Weitersuchen / Rückwärts suchen |
| ⌘E / ⇧⌘E | Auswahl für Suche / Ersetzen verwenden |
| ⌥⌘G / ⌥⇧⌘G | Alle suchen / Alle Treffer auswählen |
| ⌥⇧⌘F | Mehrfach ersetzen |
| ⌘L | Gehe zu Zeile |
| ⌃6 | Gehe zu Symbol |
| ⌘D | Nächstes Vorkommen auswählen |
| ⌃⌘G | Alle Vorkommen auswählen |
| ⌃⇧↑ / ⌃⇧↓ | Cursor darüber / darunter hinzufügen |
| ⇧⌘L | Auswahl in Zeilen aufteilen |
| ⌘/ | Kommentar ein/aus |
| ⌘] / ⌘[ | Einrücken / Ausrücken |
| ⌥⌘↑ / ⌥⌘↓ | Zeilen nach oben / unten verschieben |
| ⇧⌘D / ⇧⌘K | Zeilen duplizieren / löschen |
| ⌃⌘J | Zeilen verbinden |
| ⌃⇧⌘→ / ⌃⇧⌘← | Auswahl erweitern / verkleinern |
| ⌃Q | Absatz neu umbrechen |
| ⌃M | Zur passenden Klammer springen |
| ⌥⌘← / ⌥⌘→ | Einklappen / Ausklappen |
| ⌥⌘\| | Durch Shell-Befehl filtern |
| ⌥Esc | Wort vervollständigen |
| ⌘} / ⌘{ | Nächster / Vorheriger Tab |
| ⌘1 … ⌘9 | Zu Tab n (⌘9: letzter) |
| ⌃Tab | Zum zuletzt verwendeten Tab wechseln |
| ⇧⌘T | Geschlossenen Tab wieder öffnen |
| ⌃⌘S | Seitenleiste ein- / ausblenden |
| ⇧⌘V | Markdown-Vorschau: Editor → nebeneinander → Vorschau |
| ⌘+ / ⌘- / ⌘0 | Vergrößern / Verkleinern / Originalgröße |

Jeder Kurzbefehl lässt sich in **Einstellungen › Kurzbefehle** ändern.

## Neuerungen

- **1.7.0** Ein Fenster „Suchen und Ersetzen“, das alle geöffneten Dokumente durchsucht, mit benannten Gruppen und Groß-/Kleinschreibung beim Ersetzen, Verlauf und eingebauter Regex-Referenz; einen Ordner auf ein Editorfenster ziehen öffnet ihn als Projekt
- **1.6.0** Inkrementelle Syntaxhervorhebung beim Tippen, Suche im Hintergrund, und von anderen Apps geänderte Dateien werden automatisch neu geladen
- **1.5.0** Geteilter Editor, Vergleich nebeneinander, Versionsverlauf, Synchronisierung über iCloud Drive, Sticky Scroll, Mermaid und Formeln in der Markdown-Vorschau
- **1.4.0** Sieben weitere Sprachen für die Oberfläche: Koreanisch, Französisch, Deutsch, Spanisch, Italienisch, Portugiesisch (Brasilien) und Russisch
- **1.3.0** Symbolleiste der Vorschau für Schriften und Zoom; der PDF-Export folgt ihr
- **1.2.0** Markdown als PDF exportieren, mit Lesezeichen für Überschriften, Seitenzahlen und eigenen Schriften
- **1.1.0** Markdown-Vorschau mit geteilter Ansicht, synchronem Scrollen und zum Theme passender Code-Hervorhebung
- **1.0.2** Außerhalb von Projektfenstern durchsucht Schnell öffnen (⌘P) die offenen Tabs
- **1.0.1** Standard-Kurzbefehle von macOS: Neuer Tab, Neues Fenster, Alle sichern, Drucken, Bewegen nach Teilwörtern und mehr
- **1.0.0** Erste stabile Version

## Aus dem Quellcode bauen

```sh
# Bauen
xcodebuild -project FlaxEditor.xcodeproj -scheme FlaxEditor -configuration Debug SYMROOT="$PWD/build" build

# Unit-Tests für den Editor-Kern (ohne Xcode-Build)
cd Packages/EditorCore && swift test

# Prüfen, ob jeder Text der Oberfläche in jeder unterstützten Sprache übersetzt ist
scripts/check-localizations.py
```

Das Projekt nutzt mit Ordnern synchronisierte Gruppen, neue Quelldateien erfordern also keine Änderungen am Projekt. Die Texte der Oberfläche stehen im String Catalog `FlaxEditor/Localizable.xcstrings` (Entwicklungssprache: Englisch).

| Pfad | Inhalt |
| --- | --- |
| `FlaxEditor/App` | App-Delegate, Hauptmenü, Befehlspalette (nur Code, keine Storyboards) |
| `FlaxEditor/Document` | NSDocument und Fenster für einzelne Dateien |
| `FlaxEditor/Editor` | Textansicht, Randspalte und Faltung, Statusleiste, Hervorhebung, Markdown-Vorschau und PDF-Export |
| `FlaxEditor/Find` | Fenster „Suchen und Ersetzen“, Ergebnisse von „Alle suchen“, Regex-Referenz, Fenster „Mehrfach ersetzen“ |
| `FlaxEditor/Project` | Projektfenster: Dateibaum, Tabs, Schnell öffnen, Suche im Ordner |
| `FlaxEditor/Settings` | Einstellungsfenster und -bereiche |
| `Packages/EditorCore` | Von der Oberfläche unabhängiges Swift-Paket mit Unit-Tests: Syntaxdefinitionen und tree-sitter-Abfragen, Themes, Zeilenoperationen, mehrere Cursor, Snippets, Vervollständigung, Mehrfach ersetzen, Textumwandlungen, Markdown zu HTML |
| `design/` | Ausgangsbild des App-Symbols und sein Generator |

## Lizenz

FlaxEditor steht unter der [MIT-Lizenz](LICENSE). Die integrierten Themes sind aus anderen Projekten übernommen; tree-sitter, SwiftTreeSitter, die Sprachgrammatiken, swift-markdown und cmark-gfm werden unter ihren MIT-, BSD- und Apache-2.0-Lizenzen verwendet; siehe [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
