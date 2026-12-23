<p align="center">
  <img src="design/AppIcon-1024.png" width="128" alt="Icona di FlaxEditor">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">Un editor di testo leggero e nativo per macOS, realizzato con AppKit.</p>

<p align="center">
  <a href="README.md">English</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.zh-TW.md">繁體中文</a> · <a href="README.ko.md">한국어</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.es.md">Español</a> · <b>Italiano</b> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.ru.md">Русский</a>
</p>

![Finestra di progetto con il tema Tokyo Night: albero dei file, schede ed evidenziazione tree-sitter di un file Swift](docs/screenshots/project.png)

FlaxEditor è un editor piccolo e veloce per codice e testo semplice. Apre singoli file o intere cartelle, evidenzia 39 linguaggi (16 con tree-sitter), mostra l’anteprima del Markdown e lo esporta in PDF, e tiene ogni comando a portata di tasto. Niente Electron, niente plugin, niente servizi in background.

## In breve

- **Nativo e leggero.** Solo AppKit e TextKit, reattivo anche con file molto grandi.
- **Evidenziazione con tree-sitter** per 15 linguaggi, con analisi incrementale a ogni modifica.
- **Cursori multipli** e selezione a colonna, snippet, completamento delle parole, compressione del codice.
- **Anteprima Markdown** accanto all’editor, con scorrimento sincronizzato ed esportazione in PDF.
- **Progetti**: albero dei file, schede, apertura rapida con ⌘P, ricerca nella cartella, struttura.
- **Finestra Trova e sostituisci**: espressioni regolari con gruppi con nome e conversione maiuscole/minuscole, in tutti i documenti aperti, con i risultati raggruppati per file.
- **Strumenti di testo in blocco**: Sostituzione multipla, operazioni sulle righe e trasformazioni del testo.
- **Esci quando vuoi.** ⌘Q non chiede mai di salvare; all’avvio successivo tornano tutte le finestre, le schede e le modifiche non salvate.
- **20 temi**, temi JSON personalizzati e un’interfaccia in 11 lingue.

## Funzionalità

### Modifica

![Cinque cursori, uno su ogni occorrenza di una parola](docs/screenshots/multi-cursor.png)

- Cursori multipli: ⌘D seleziona l’occorrenza successiva, ⌃⌘G tutte le occorrenze, ⌃⇧↑ / ⌃⇧↓ aggiungono un cursore sopra o sotto, ⌥-trascina crea una selezione a colonna, ⇧⌘L divide la selezione in righe
- Corrispondenza delle parentesi, chiusura automatica delle coppie, rientro intelligente in base al linguaggio e compressione del codice
- Espandi / riduci la selezione secondo la sintassi (⌃⇧⌘→ / ⌃⇧⌘←): parola, stringa, parentesi, istruzione, funzione, per ogni cursore
- Digitare una virgoletta o una parentesi racchiude la selezione; in Markdown anche * _ ~
- Lo scorrimento fisso tiene in alto la funzione, il tipo o il titolo corrente; un clic ci porta lì
- Riformatta paragrafo (⌃Q) a una larghezza fissa, mantenendo simboli di commento, citazioni e rientro degli elenchi
- Invio continua gli elenchi Markdown: puntati, numerati (rinumerando i successivi) e di attività; su un elemento vuoto termina l’elenco
- Evidenzia le altre occorrenze della parola selezionata
- Completamento delle parole dal documento, dalle parole chiave del linguaggio, dalle altre schede aperte e dagli snippet
- Snippet con punti di tabulazione e segnaposto collegati; aggiungi i tuoi in JSON
- Spostare, duplicare, eliminare e unire righe, attivare o disattivare i commenti, muoversi per sottoparole
- Filtrare la selezione con qualsiasi comando shell (⌥⌘|)
- Formattare con un proprio comando per ogni linguaggio (come `prettier --stdin-filepath {file}`), al salvataggio con ⌘S o con **Testo › Formatta ora**: vengono sostituite solo le righe che cambiano, quindi cursori e ripiegamenti restano al loro posto (**Impostazioni › File**)

### Evidenziazione della sintassi

- tree-sitter per Swift, Python, JavaScript, TypeScript / TSX, JSON, Go, Rust, C, C++, Bash, Markdown, HTML, CSS e YAML: analisi incrementale a ogni modifica, viene interrogata solo l’area visibile, e i linguaggi incorporati sono colorati nei blocchi di codice Markdown e in `<script>` / `<style>` HTML; anche la struttura e la compressione del codice seguono l’albero sintattico
- Definizioni con espressioni regolari per gli altri linguaggi (Java, Kotlin, Objective-C, SQL, XML, Dockerfile, Makefile, C#, PHP, Ruby, Lua, TOML, LaTeX…), per i file molto grandi e quando tree-sitter è disattivato in **Impostazioni › Sintassi**
- Aggiungi o sostituisci linguaggi con le tue definizioni JSON e associa loro le estensioni

### Anteprima Markdown ed esportazione PDF

![Un README accanto alla sua anteprima dal vivo, con una tabella, un diagramma Mermaid, formule e un elenco di attività](docs/screenshots/markdown-preview.png)

- ⇧⌘V alterna un file Markdown tra solo editor, editor e anteprima affiancati, e solo anteprima
- Markdown in stile GitHub: tabelle, elenchi di attività, barrato, avvisi e link semplici; i blocchi di codice usano l’evidenziazione tree-sitter e i colori del tema dell’editor
- Si aggiorna mentre scrivi, sostituendo solo i blocchi cambiati; editor e anteprima scorrono insieme
- Sicura per impostazione predefinita: nessuno script nella pagina, e le immagini remote restano disattivate finché non le attivi; le immagini locali e i link ad altri file `.md` funzionano
- Una barra degli strumenti sceglie i font del testo e del codice e ingrandisce il testo
- **File › Esporta come PDF…** impagina secondo il formato carta, con segnalibri per i titoli, numeri di pagina e link cliccabili
- Incolla o trascina un’immagine in un file Markdown: viene salvata in una cartella `assets` accanto al documento e collegata con un percorso relativo

### Progetti e schede

- Apri una cartella per avere un albero dei file che segue le modifiche sul disco, la struttura del file corrente e la ricerca nella cartella (⇧⌘F), comprese le modifiche non salvate
- Trascina una cartella su una finestra dell’editor per aprirla come progetto
- Crea, rinomina e sposta nel Cestino file e cartelle direttamente nell’albero dei file; le schede aperte seguono il cambio di nome
- L’apertura rapida con ⌘P trova i file per corrispondenza approssimativa; fuori da una finestra di progetto cerca tra le schede aperte
- Schede con modalità anteprima, passaggio alla scheda usata di recente (⌃Tab) e riapertura delle schede chiuse (⇧⌘T)
- Ogni progetto ricorda le sue schede e le posizioni del cursore
- **Vista › Dividi editor**: un secondo pannello a destra (⌘\) o in basso (⌥⌘\), sullo stesso file o su un altro; le schede e l’albero dei file offrono Apri nella divisione

### Palette dei comandi

- ⇧⌘P elenca tutti i comandi dei menu con le loro abbreviazioni; digita qualche lettera per eseguirne uno qualsiasi
- Vai al simbolo (⌃6) e Vai alla riga (⌘L, anche `riga:colonna`)

### Trova e sostituisci

![Finestra Trova e sostituisci che cerca in tutti i documenti aperti, con i risultati di Trova tutto raggruppati per file](docs/screenshots/find-replace.png)

- Una finestra mobile Trova e sostituisci (⌘F, ⌥⌘F) con campi su più righe, cronologia di ricerca e sostituzione e il numero di corrispondenze aggiornato mentre scrivi
- Cerca nel documento corrente, nella selezione o in tutti i documenti aperti
- Espressioni regolari con gruppi con nome; la sostituzione accetta `$1`, `${name}`, e `\U` `\L` `\E` e `\u` `\l` per cambiare maiuscole e minuscole; un menu Inserisci regex e un riferimento della sintassi integrato nella tua lingua
- Trova tutto (⌥⌘G) elenca ogni corrispondenza raggruppata per documento; fai clic o usa ↑↓ per saltare, e ⌘↩ sostituisce solo il risultato selezionato; Seleziona tutte le corrispondenze le trasforma in cursori multipli
- Sostituzione multipla (⌥⇧⌘F) applica un elenco ordinato di regole in un unico passo di annullamento, mostra le corrispondenze di ogni regola e segnala i pattern non validi; salva insiemi di regole con un nome, importali ed esportali

### Strumenti per il testo

- Righe: ordinare (anche per pattern o lunghezza), rimuovere o contare i duplicati, invertire, mescolare, filtrare, cambiare maiuscole e minuscole, numerare, aggiungere un prefisso o un suffisso
- Testo › Trasforma: larghezza piena ↔ mezza larghezza, normalizzazione Unicode (NFC, NFD, NFKC, NFKD, NFKC Casefold), codifica / decodifica URL e Base64, entità HTML ed escape di stringhe JSON, formattare o minimizzare JSON e XML, rientro con spazi o tabulazioni, unire le righe vuote
- Racchiudere la selezione tra virgolette, parentesi o qualsiasi coppia personalizzata
- Conteggio facoltativo nella barra di stato: caratteri, parole, righe o byte, della selezione se presente

### File e sessioni

- Rileva codifiche e fine riga (UTF-8, UTF-16, GB18030, Big5, Shift_JIS, EUC-KR…) e li converte dalla barra di stato
- Segue `.editorconfig`: rientri, fine riga, codifica dei nuovi file, spazi a fine riga e a capo finale, file per file; la barra di stato mostra da quale file provengono le regole
- I file grandi restano fluidi: indice delle righe incrementale, analisi lessicale in background, evidenziazione solo della parte visibile
- ⌘Q esce senza chiedere di salvare; l’avvio successivo ripristina ogni finestra, scheda, posizione del cursore e dello scorrimento, la barra laterale, i documenti senza titolo e le modifiche non salvate
- **File › Cronologia versioni…** confronta il documento con le versioni precedenti conservate da macOS e ne ripristina una in un solo passaggio annullabile; dopo un arresto anomalo, l’avvio successivo recupera le modifiche non salvate
- Strumento da riga di comando `flax`: `flax .` apre una cartella, `flax file:42` un file a una riga, e `git config --global core.editor "flax --wait"` rende FlaxEditor l’editor di Git (si installa in **Impostazioni › Generali › Strumento da riga di comando**)

### Aspetto e impostazioni

- 20 temi inclusi (Flax Graphite, Flax Bloom, One Dark, Dracula, Monokai, Nord, Tokyo Night, Gruvbox, Catppuccin, Solarized, GitHub…), temi JSON personalizzati e temi chiaro e scuro separati che seguono il sistema
- Numeri di riga con indicatori opzionali delle modifiche Git (righe aggiunte, modificate ed eliminate dall’ultimo commit), evidenziazione della riga corrente, caratteri invisibili, guide di rientro, spessore del font e altezza della riga regolabili
- Ogni modifica nelle Impostazioni si applica subito; riassegna qualsiasi comando di menu; esporta, importa o ripristina tutte le impostazioni
- Sincronizzazione facoltativa tramite iCloud Drive: impostazioni, abbreviazioni e temi, sintassi e snippet personalizzati ti seguono sugli altri Mac, e i nuovi documenti chiusi senza salvare finiscono in **iCloud Drive › FlaxEditor › Drafts** invece di andare persi (**Impostazioni › Generali › iCloud Drive**)
- Interfaccia in inglese, giapponese, cinese semplificato, cinese tradizionale, coreano, francese, tedesco, spagnolo, italiano, portoghese (Brasile) e russo, oppure Come il sistema (**Impostazioni › Generali › Lingua**)

## Prestazioni

FlaxEditor a confronto con CotEditor 7.2.0 su un MacBook Pro (M4 Pro, 24 GB) con macOS 27.2.1, dicembre 2026. Ogni valore è la mediana di 5 esecuzioni (3 per i file da 50 MB). Più basso è meglio.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/benchmarks/performance-dark.svg">
  <img src="docs/benchmarks/performance-light.svg" alt="Tempo di assestamento e memoria aprendo file da 1, 10 e 50 MB" width="880">
</picture>

| Test | App | Finestra visibile (ms) | Assestato (s) | Memoria (MB) |
| --- | --- | ---: | ---: | ---: |
| Avvio senza file | FlaxEditor | 300 | 0.35 | 44 |
|  | CotEditor | 388 | 0.63 | 49 |
| 4 KB Swift | FlaxEditor | 360 | 1.10 | 76 |
|  | CotEditor | 938 | 1.98 | 87 |
| 1 MB Swift | FlaxEditor | 376 | 1.27 | 110 |
|  | CotEditor | 952 | 1.87 | 141 |
| 10 MB Swift | FlaxEditor | 447 | 1.83 | 237 |
|  | CotEditor | 1046 | 10.12 | 633 |
| 50 MB Swift | FlaxEditor | 687 | 7.44 | 509 |
|  | CotEditor | 1390 | 141.38 | 3143 |
| 1 MB testo semplice | FlaxEditor | 381 | 0.98 | 54 |
|  | CotEditor | 424 | 1.45 | 76 |
| 10 MB testo semplice | FlaxEditor | 405 | 0.97 | 75 |
|  | CotEditor | 498 | 1.51 | 187 |
| 50 MB testo semplice | FlaxEditor | 585 | 1.07 | 181 |
|  | CotEditor | 781 | 1.82 | 410 |

Dimensione dell’app: FlaxEditor 22 MB, CotEditor 136 MB.

- **Finestra visibile** è il tempo dalla richiesta di avvio alla comparsa della finestra del documento. **Assestato** arriva fino a quando l’uso della CPU torna a riposo e comprende caricamento, impaginazione ed evidenziazione della sintassi. **Memoria** è l’impronta di memoria fisica in quel momento, come in Monitoraggio Attività.
- Ogni test avvia l’app da zero con le impostazioni predefinite. I file di codice sono i sorgenti Swift di FlaxEditor ripetuti fino alla dimensione indicata; il testo semplice è prosa generata.
- Oltre i 3 milioni di caratteri FlaxEditor evidenzia solo il testo attorno all’area visibile mentre scorri, e oltre i 5 milioni usa le espressioni regolari al posto di tree-sitter. CotEditor evidenzia l’intero file: da qui viene gran parte del divario sui file di codice da 10 e 50 MB.
- Per riprodurre i risultati esegui `benchmarks/run.sh`. Lo script misura copie delle due app con identificatori di bundle propri, quindi impostazioni e documenti aperti restano intatti. Il metodo è descritto in [benchmarks/README.md](benchmarks/README.md).

## Installazione

Richiede macOS 13 o versioni successive, e Xcode 16 o successivo per la compilazione.

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

`scripts/install.sh` compila una versione Release, la installa in `/Applications` (o in `~/Applications` se la prima non è scrivibile), la registra presso Launch Services e la apre. Se FlaxEditor è in esecuzione, prima gli viene chiesto di uscire. Aggiungi `--no-launch` per non aprire l’app.

## Abbreviazioni da tastiera

| | |
| --- | --- |
| ⇧⌘P | Palette dei comandi |
| ⌘P | Apertura rapida |
| ⌥⌘O | Apri cartella |
| ⌘T / ⇧⌘N | Nuova scheda / Nuova finestra |
| ⌥⌘S | Salva tutto |
| ⇧⌘F | Trova nella cartella |
| ⌘F / ⌥⌘F | Trova / Trova e sostituisci |
| ⌘G / ⇧⌘G | Trova successivo / precedente |
| ⌘E / ⇧⌘E | Usa selezione per la ricerca / la sostituzione |
| ⌥⌘G / ⌥⇧⌘G | Trova tutto / Seleziona tutte le corrispondenze |
| ⌥⇧⌘F | Sostituzione multipla |
| ⌘L | Vai alla riga |
| ⌃6 | Vai al simbolo |
| ⌘D | Seleziona occorrenza successiva |
| ⌃⌘G | Seleziona tutte le occorrenze |
| ⌃⇧↑ / ⌃⇧↓ | Aggiungi cursore sopra / sotto |
| ⇧⌘L | Dividi la selezione in righe |
| ⌘/ | Attiva/disattiva commento |
| ⌘] / ⌘[ | Aumenta / Riduci rientro |
| ⌥⌘↑ / ⌥⌘↓ | Sposta le righe su / giù |
| ⇧⌘D / ⇧⌘K | Duplica / elimina le righe |
| ⌃⌘J | Unisci righe |
| ⌃⇧⌘→ / ⌃⇧⌘← | Espandi / Riduci selezione |
| ⌃Q | Riformatta paragrafo |
| ⌃M | Vai alla parentesi corrispondente |
| ⌥⌘← / ⌥⌘→ | Comprimi / Espandi |
| ⌥⌘\| | Filtra con comando shell |
| ⌥Esc | Completa parola |
| ⌘} / ⌘{ | Scheda successiva / precedente |
| ⌘1 … ⌘9 | Vai alla scheda n (⌘9: l’ultima) |
| ⌃Tab | Passa alla scheda usata di recente |
| ⇧⌘T | Riapri scheda chiusa |
| ⌃⌘S | Mostra / nascondi barra laterale |
| ⇧⌘V | Anteprima Markdown: editor → affiancati → anteprima |
| ⌘+ / ⌘- / ⌘0 | Ingrandisci / Riduci / Dimensioni reali |

Ogni abbreviazione si può modificare in **Impostazioni › Abbreviazioni**.

## Novità

- **1.7.0** Una finestra Trova e sostituisci che cerca in tutti i documenti aperti, con gruppi con nome e conversione maiuscole/minuscole nella sostituzione, cronologia e un riferimento delle espressioni regolari integrato; trascina una cartella su una finestra dell’editor per aprirla come progetto
- **1.6.0** Evidenziazione della sintassi incrementale durante la digitazione, ricerca in background e ricaricamento automatico dei file modificati da altre app
- **1.5.0** Editor diviso, confronto affiancato, cronologia delle versioni, sincronizzazione con iCloud Drive, scorrimento fisso, Mermaid e formule nell’anteprima Markdown
- **1.4.0** Sette nuove lingue dell’interfaccia: coreano, francese, tedesco, spagnolo, italiano, portoghese (Brasile) e russo
- **1.3.0** Barra degli strumenti dell’anteprima per font e zoom; l’esportazione PDF la segue
- **1.2.0** Esporta il Markdown in PDF con segnalibri dei titoli, numeri di pagina e font personalizzati
- **1.1.0** Anteprima Markdown con vista affiancata, scorrimento sincronizzato ed evidenziazione del codice in tinta con il tema
- **1.0.2** Fuori dalle finestre di progetto, l’apertura rapida con ⌘P cerca tra le schede aperte
- **1.0.1** Abbreviazioni standard di macOS: Nuova scheda, Nuova finestra, Salva tutto, Stampa, spostamento per sottoparole e altro
- **1.0.0** Prima versione stabile

## Compilare dai sorgenti

```sh
# Compilare
xcodebuild -project FlaxEditor.xcodeproj -scheme FlaxEditor -configuration Debug SYMROOT="$PWD/build" build

# Test unitari del nucleo dell’editor (senza compilare con Xcode)
cd Packages/EditorCore && swift test

# Verificare che ogni testo dell’interfaccia sia tradotto in ogni lingua supportata
scripts/check-localizations.py
```

Il progetto usa gruppi sincronizzati con le cartelle, quindi i nuovi file sorgente non richiedono modifiche al progetto. I testi dell’interfaccia si trovano nello String Catalog `FlaxEditor/Localizable.xcstrings` (lingua di sviluppo: inglese).

| Percorso | Contenuto |
| --- | --- |
| `FlaxEditor/App` | Delegate dell’app, menu principale, palette dei comandi (solo codice, nessuno storyboard) |
| `FlaxEditor/Document` | NSDocument e finestre a file singolo |
| `FlaxEditor/Editor` | Vista di testo, margine e compressione, barra di stato, evidenziazione, anteprima Markdown ed esportazione PDF |
| `FlaxEditor/Find` | Finestra Trova e sostituisci, risultati di Trova tutto, riferimento delle espressioni regolari, pannello Sostituzione multipla |
| `FlaxEditor/Project` | Finestra di progetto: albero dei file, schede, apertura rapida, ricerca nella cartella |
| `FlaxEditor/Settings` | Finestra e pannelli delle Impostazioni |
| `Packages/EditorCore` | Pacchetto Swift indipendente dall’interfaccia, con test unitari: definizioni di sintassi e query tree-sitter, temi, operazioni sulle righe, cursori multipli, snippet, completamento, sostituzione multipla, trasformazioni del testo, Markdown in HTML |
| `design/` | Immagine originale dell’icona e il suo generatore |

## Licenza

FlaxEditor è distribuito con la [licenza MIT](LICENSE). I temi inclusi sono adattati da altri progetti; tree-sitter, SwiftTreeSitter, le grammatiche dei linguaggi, swift-markdown e cmark-gfm sono usati secondo le loro licenze MIT, BSD e Apache 2.0; vedi [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
