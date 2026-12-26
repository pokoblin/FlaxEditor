<p align="center">
  <img src="design/AppIcon-1024.png" width="144" alt="FlaxEditor">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">
  Un editor di testo nativo per macOS, piccolo e veloce.<br>
  Pensato per note, Markdown e testo semplice, con ogni comando a portata di tastiera.
</p>

<p align="center">
  <a href="https://github.com/pokoblin/FlaxEditor/releases/latest"><b>Scarica</b></a>
  &nbsp;·&nbsp; <a href="#funzionalità">Funzionalità</a>
  &nbsp;·&nbsp; <a href="#abbreviazioni-da-tastiera">Abbreviazioni da tastiera</a>
  &nbsp;·&nbsp; <a href="#compilare-dai-sorgenti">Compila</a>
</p>

<p align="center">
  <sub><a href="README.md">English</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.zh-TW.md">繁體中文</a> · <a href="README.ko.md">한국어</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.es.md">Español</a> · <b>Italiano</b> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.ru.md">Русский</a></sub>
</p>

<p align="center">
  <img src="docs/screenshots/bloom-dark.png" width="980" alt="Una nota di viaggio in Markdown accanto alla sua anteprima dal vivo, con il tema Flax Bloom Dark">
</p>

<h3 align="center">Scrivi in Markdown, vedi la pagina</h3>

<p align="center">
  L’anteprima segue ciò che scrivi e scorre con te.<br>
  Tabelle, elenchi di attività, diagrammi Mermaid e formule sono inclusi, e tutto si esporta in PDF.
</p>

<p align="center">
  <img src="docs/screenshots/bloom-light.png" width="980" alt="Un itinerario in testo semplice con cinque cursori, uno su ogni “to confirm”, con il tema Flax Bloom Light">
</p>

<h3 align="center">Cambia tutto in una volta</h3>

<p align="center">
  Metti un cursore su ogni occorrenza, o trascina per selezionare una colonna, e scrivi una volta sola.<br>
  Ordina, ripulisci e converti interi blocchi di testo dal menu Testo.
</p>

## Funzionalità

<table>
  <tr>
    <td width="50%" valign="top">
      <b>Modifica</b><br>
      Cursori multipli, selezione a colonna, snippet, completamento delle parole, compressione del codice e paragrafi riformattati alla larghezza scelta.
    </td>
    <td width="50%" valign="top">
      <b>Trova e sostituisci</b><br>
      Espressioni regolari con gruppi con nome e conversione di maiuscole e minuscole, nel documento, in tutti i file aperti o in un’intera cartella.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Strumenti di testo</b><br>
      Ordina, filtra, numera le righe ed elimina i duplicati. Converti forme Unicode, URL, Base64, entità HTML, JSON e XML.
    </td>
    <td valign="top">
      <b>Cartelle e schede</b><br>
      Albero dei file, apertura rapida, struttura ed editor diviso, con indicatori opzionali delle modifiche Git.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Esci quando vuoi</b><br>
      ⌘Q non chiede mai di salvare. Al prossimo avvio ritrovi finestre, schede e modifiche non salvate.
    </td>
    <td valign="top">
      <b>Qualsiasi file</b><br>
      39 linguaggi evidenziati, codifiche dell’Asia orientale rilevate, supporto per <code>.editorconfig</code> e file grandi sempre fluidi.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Il tuo stile</b><br>
      Flax Bloom segue l’aspetto chiaro o scuro del sistema. Scegli tra 20 temi o scrivi il tuo in JSON.
    </td>
    <td valign="top">
      <b>Di casa sul Mac</b><br>
      AppKit puro, interfaccia in 11 lingue, sincronizzazione opzionale con iCloud Drive e comando <code>flax</code> per il terminale.
    </td>
  </tr>
</table>

## Installazione

Scarica il DMG dall’[ultima versione](https://github.com/pokoblin/FlaxEditor/releases/latest) e trascina FlaxEditor in Applicazioni. Richiede macOS 13 o versioni successive, su chip Apple o Intel.

## Abbreviazioni da tastiera

<table>
  <tr>
    <td width="15%" align="right">⇧⌘P</td>
    <td width="35%">Tavolozza comandi</td>
    <td width="15%" align="right">⌘D</td>
    <td width="35%">Seleziona occorrenza successiva</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘P</td>
    <td width="35%">Apertura rapida</td>
    <td width="15%" align="right">⌃⌘G</td>
    <td width="35%">Seleziona tutte le occorrenze</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘F</td>
    <td width="35%">Trova</td>
    <td width="15%" align="right">⌥ trascina</td>
    <td width="35%">Selezione a colonna</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌥⌘F</td>
    <td width="35%">Trova e sostituisci</td>
    <td width="15%" align="right">⌥⌘↑ / ⌥⌘↓</td>
    <td width="35%">Sposta righe</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘F</td>
    <td width="35%">Trova nella cartella</td>
    <td width="15%" align="right">⌃Q</td>
    <td width="35%">Riformatta paragrafo</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘V</td>
    <td width="35%">Anteprima Markdown</td>
    <td width="15%" align="right">⇧⌘T</td>
    <td width="35%">Riapri scheda chiusa</td>
  </tr>
</table>

La tavolozza comandi mostra ogni comando con la sua abbreviazione. Puoi cambiarle in **Impostazioni › Abbreviazioni**.

## Compilare dai sorgenti

Con Xcode 16 o successivo:

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

Lo script compila una versione Release, la installa in `/Applications` e la apre. Il nucleo, indipendente dall’interfaccia, è un pacchetto Swift con i propri test: `cd Packages/EditorCore && swift test`.

## Licenza

[MIT](LICENSE). Temi, grammatiche e librerie inclusi sono elencati in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
