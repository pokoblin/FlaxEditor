<p align="center">
  <img src="design/AppIcon-1024.png" width="128" alt="Icône de FlaxEditor">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">Un éditeur de texte léger et natif pour macOS, construit avec AppKit.</p>

<p align="center">
  <a href="README.md">English</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.zh-TW.md">繁體中文</a> · <a href="README.ko.md">한국어</a> · <b>Français</b> · <a href="README.de.md">Deutsch</a> · <a href="README.es.md">Español</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.ru.md">Русский</a>
</p>

![Fenêtre de projet avec le thème Tokyo Night : arborescence, onglets et coloration tree-sitter d’un fichier Swift](docs/screenshots/project.png)

FlaxEditor est un éditeur petit et rapide pour le code et le texte brut. Il ouvre un fichier seul ou un dossier entier, colore 39 langages (dont 16 avec tree-sitter), affiche un aperçu du Markdown et l’exporte en PDF, et met chaque commande à portée d’un raccourci. Pas d’Electron, pas de plugins, pas de services en arrière-plan.

## Points forts

- **Natif et léger.** Uniquement AppKit et TextKit, et réactif même sur de très gros fichiers.
- **Coloration tree-sitter** pour 15 langages, avec une analyse incrémentale à chaque modification.
- **Curseurs multiples** et sélection en colonne, extraits de code, complétion de mots, repli du code.
- **Aperçu Markdown** à côté de l’éditeur, défilement synchronisé et export PDF.
- **Projets** : arborescence, onglets, ouverture rapide ⌘P, recherche dans le dossier, structure.
- **Fenêtre Rechercher et remplacer** : expressions régulières avec groupes nommés et changement de casse, dans tous les documents ouverts, résultats regroupés par fichier.
- **Outils de traitement par lot** : Remplacement multiple, opérations sur les lignes et transformations de texte.
- **Quittez à tout moment.** ⌘Q ne demande jamais d’enregistrer ; au lancement suivant, chaque fenêtre, onglet et modification non enregistrée est restauré.
- **20 thèmes**, thèmes JSON personnalisés et une interface en 11 langues.

## Fonctionnalités

### Édition

![Cinq curseurs, un sur chaque occurrence d’un mot](docs/screenshots/multi-cursor.png)

- Curseurs multiples : ⌘D sélectionne l’occurrence suivante, ⌃⌘G toutes les occurrences, ⌃⇧↑ / ⌃⇧↓ ajoutent un curseur au-dessus ou en dessous, ⌥-glisser crée une sélection en colonne, ⇧⌘L divise la sélection en lignes
- Correspondance des parenthèses, fermeture automatique des paires, indentation intelligente selon le langage, repli du code
- Étendre / réduire la sélection selon la syntaxe (⌃⇧⌘→ / ⌃⇧⌘←) : mot, chaîne, parenthèses, instruction, fonction, pour chaque curseur
- Taper un guillemet ou une parenthèse entoure la sélection ; en Markdown aussi * _ ~
- Le défilement épinglé garde en haut la fonction, le type ou le titre englobant ; un clic y mène
- Reformater le paragraphe (⌃Q) à une largeur donnée, en gardant marques de commentaire, citations et retrait des listes
- Retour poursuit les listes Markdown : puces, numéros (la suite est renumérotée) et cases à cocher ; sur un élément vide, il termine la liste
- Mise en évidence des autres occurrences du mot sélectionné
- Complétion de mots à partir du document, des mots-clés du langage, des autres onglets ouverts et des extraits
- Extraits avec points d’arrêt de tabulation et champs liés ; ajoutez les vôtres en JSON
- Déplacer, dupliquer, supprimer et joindre des lignes, commenter / décommenter, se déplacer par sous-mot
- Filtrer la sélection avec n’importe quelle commande shell (⌥⌘|)
- Formater avec votre propre commande par langage (par exemple `prettier --stdin-filepath {file}`), à l’enregistrement par ⌘S ou avec **Texte › Formater maintenant** : seules les lignes modifiées sont remplacées, curseurs et replis restent en place (**Réglages › Fichiers**)

### Coloration syntaxique

- tree-sitter pour Swift, Python, JavaScript, TypeScript / TSX, JSON, Go, Rust, C, C++, Bash, Markdown, HTML, CSS et YAML : analyse incrémentale à chaque modification, seule la zone visible est interrogée, et les langages imbriqués sont colorés dans les blocs de code Markdown et dans les `<script>` / `<style>` HTML ; la structure et le repli du code suivent aussi l’arbre syntaxique
- Des définitions par expressions régulières pour les autres langages (Java, Kotlin, Objective-C, SQL, XML, Dockerfile, Makefile, C#, PHP, Ruby, Lua, TOML, LaTeX…), pour les très gros fichiers et lorsque tree-sitter est désactivé dans **Réglages › Syntaxe**
- Ajoutez ou remplacez des langages avec vos propres définitions JSON et associez-leur des extensions

### Aperçu Markdown et export PDF

![Un README à côté de son aperçu en direct, avec un tableau, un diagramme Mermaid, des maths et une liste de tâches](docs/screenshots/markdown-preview.png)

- ⇧⌘V fait passer un fichier Markdown par trois modes : éditeur seul, éditeur et aperçu côte à côte, aperçu seul
- Markdown à la GitHub : tableaux, listes de tâches, texte barré, alertes et liens nus ; les blocs de code utilisent la coloration tree-sitter et les couleurs du thème de l’éditeur
- Mise à jour pendant la frappe, en ne remplaçant que les blocs modifiés ; l’éditeur et l’aperçu défilent ensemble
- Sûr par défaut : aucun script dans la page, et les images distantes restent désactivées tant que vous ne les activez pas ; les images locales et les liens vers d’autres fichiers `.md` fonctionnent
- Une barre d’outils choisit les polices du texte et du code et zoome le texte
- **Fichier › Exporter au format PDF…** pagine selon votre format de papier, avec signets pour les titres, numéros de page et liens cliquables
- Collez ou déposez une image dans un fichier Markdown : elle est enregistrée dans un dossier `assets` à côté du document et liée par un chemin relatif

### Projets et onglets

- Ouvrez un dossier pour obtenir une arborescence qui suit les changements sur le disque, la structure du fichier courant et la recherche dans le dossier (⇧⌘F), modifications non enregistrées comprises
- Déposez un dossier sur une fenêtre d’édition pour l’ouvrir comme projet
- Créez, renommez ou placez dans la corbeille fichiers et dossiers directement dans l’arborescence ; les onglets ouverts suivent le changement de nom
- L’ouverture rapide ⌘P trouve les fichiers par correspondance approximative ; hors d’une fenêtre de projet, elle cherche parmi les onglets ouverts
- Onglets avec mode aperçu, passage à l’onglet récemment utilisé (⌃Tab) et réouverture des onglets fermés (⇧⌘T)
- Chaque projet retient ses onglets et la position des curseurs
- **Présentation › Diviser l’éditeur** : un second panneau à droite (⌘\) ou en bas (⌥⌘\), sur le même fichier ou un autre ; les onglets et l’arborescence proposent Ouvrir dans la division

### Palette de commandes

- ⇧⌘P liste toutes les commandes des menus avec leur raccourci ; tapez quelques lettres pour exécuter n’importe laquelle
- Aller au symbole (⌃6) et Aller à la ligne (⌘L, accepte aussi `ligne:colonne`)

### Rechercher et remplacer

![Fenêtre Rechercher et remplacer qui cherche dans tous les documents ouverts, avec les résultats de Tout rechercher regroupés par fichier](docs/screenshots/find-replace.png)

- Une fenêtre flottante Rechercher et remplacer (⌘F, ⌥⌘F) avec des champs multilignes, l’historique des recherches et des remplacements, et le nombre de correspondances mis à jour pendant la frappe
- Recherche dans le document actuel, la sélection ou tous les documents ouverts
- Expressions régulières avec groupes nommés ; le remplacement accepte `$1`, `${name}`, ainsi que `\U` `\L` `\E` et `\u` `\l` pour changer la casse ; un menu Insérer une regex et une référence de syntaxe intégrée dans votre langue
- Tout rechercher (⌥⌘G) liste chaque correspondance, regroupée par document ; cliquez ou utilisez ↑↓ pour y aller, et ⌘↩ remplace uniquement le résultat sélectionné ; Sélectionner toutes les correspondances les transforme en curseurs multiples
- Remplacement multiple (⌥⇧⌘F) applique une liste ordonnée de règles en une seule annulation, affiche les correspondances de chaque règle et signale les motifs invalides ; enregistrez des jeux de règles nommés, importez-les et exportez-les

### Outils de texte

- Lignes : trier (aussi par motif ou par longueur), supprimer ou compter les doublons, inverser, mélanger, filtrer, changer la casse, numéroter, ajouter un préfixe ou un suffixe
- Texte › Transformer : pleine chasse ↔ demi-chasse, normalisation Unicode (NFC, NFD, NFKC, NFKD, NFKC Casefold), encodage / décodage URL et Base64, entités HTML et échappement de chaînes JSON, formater ou minifier du JSON et du XML, indentation en espaces ou en tabulations, fusion des lignes vides
- Entourer la sélection de guillemets, de parenthèses ou de toute paire personnalisée
- Décompte facultatif dans la barre d’état : caractères, mots, lignes ou octets, pour la sélection s’il y en a une

### Fichiers et sessions

- Détecte les encodages et les fins de ligne (UTF-8, UTF-16, GB18030, Big5, Shift_JIS, EUC-KR…) et les convertit depuis la barre d’état
- Respecte `.editorconfig` : indentation, fins de ligne, encodage des nouveaux fichiers, espaces en fin de ligne et saut de ligne final, fichier par fichier ; la barre d’état indique de quel fichier viennent les règles
- Les gros fichiers restent fluides : index des lignes incrémental, analyse lexicale en arrière-plan, coloration de la seule partie visible
- ⌘Q quitte sans demander d’enregistrer ; au lancement suivant, chaque fenêtre, onglet, position du curseur et du défilement, la barre latérale, les documents sans titre et les modifications non enregistrées sont restaurés
- **Fichier › Historique des versions…** compare le document aux versions antérieures conservées par macOS et en restaure une en une seule étape annulable ; après un plantage, le lancement suivant récupère les modifications non enregistrées
- Outil en ligne de commande `flax` : `flax .` ouvre un dossier, `flax file:42` un fichier à une ligne donnée, et `git config --global core.editor "flax --wait"` fait de FlaxEditor l’éditeur de Git (à installer dans **Réglages › Général › Outil en ligne de commande**)

### Apparence et réglages

- 20 thèmes intégrés (Flax Graphite, Flax Bloom, One Dark, Dracula, Monokai, Nord, Tokyo Night, Gruvbox, Catppuccin, Solarized, GitHub…), thèmes JSON personnalisés, et des thèmes clair et sombre distincts qui suivent le système
- Numéros de ligne avec marqueurs optionnels des modifications Git (lignes ajoutées, modifiées et supprimées depuis le dernier commit), mise en évidence de la ligne courante, caractères invisibles, guides d’indentation, graisse de la police et hauteur de ligne réglables
- Chaque changement dans les Réglages s’applique immédiatement ; réassignez n’importe quelle commande de menu ; exportez, importez ou réinitialisez tous les réglages
- Synchronisation facultative via iCloud Drive : réglages, raccourcis et thèmes, syntaxes et extraits personnalisés vous suivent sur vos autres Mac, et les nouveaux documents fermés sans enregistrer vont dans **iCloud Drive › FlaxEditor › Drafts** au lieu d’être perdus (**Réglages › Général › iCloud Drive**)
- Interface en anglais, japonais, chinois simplifié, chinois traditionnel, coréen, français, allemand, espagnol, italien, portugais (Brésil) et russe, ou Selon le système (**Réglages › Général › Langue**)

## Performances

FlaxEditor face à CotEditor 7.2.0 sur un MacBook Pro (M4 Pro, 24 Go) sous macOS 27.2.1, décembre 2026. Chaque valeur est la médiane de 5 essais (3 pour les fichiers de 50 Mo). Plus c’est bas, mieux c’est.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/benchmarks/performance-dark.svg">
  <img src="docs/benchmarks/performance-light.svg" alt="Temps jusqu’au repos et mémoire à l’ouverture de fichiers de 1, 10 et 50 Mo" width="880">
</picture>

| Test | App | Fenêtre affichée (ms) | Stabilisé (s) | Mémoire (Mo) |
| --- | --- | ---: | ---: | ---: |
| Lancement sans fichier | FlaxEditor | 300 | 0.35 | 44 |
|  | CotEditor | 388 | 0.63 | 49 |
| 4 Ko Swift | FlaxEditor | 360 | 1.10 | 76 |
|  | CotEditor | 938 | 1.98 | 87 |
| 1 Mo Swift | FlaxEditor | 376 | 1.27 | 110 |
|  | CotEditor | 952 | 1.87 | 141 |
| 10 Mo Swift | FlaxEditor | 447 | 1.83 | 237 |
|  | CotEditor | 1046 | 10.12 | 633 |
| 50 Mo Swift | FlaxEditor | 687 | 7.44 | 509 |
|  | CotEditor | 1390 | 141.38 | 3143 |
| 1 Mo texte brut | FlaxEditor | 381 | 0.98 | 54 |
|  | CotEditor | 424 | 1.45 | 76 |
| 10 Mo texte brut | FlaxEditor | 405 | 0.97 | 75 |
|  | CotEditor | 498 | 1.51 | 187 |
| 50 Mo texte brut | FlaxEditor | 585 | 1.07 | 181 |
|  | CotEditor | 781 | 1.82 | 410 |

Taille de l’app : FlaxEditor 22 Mo, CotEditor 136 Mo.

- **Fenêtre affichée** : temps entre la demande de lancement et l’apparition de la fenêtre du document. **Stabilisé** : jusqu’au retour du processeur au repos, chargement, mise en page et coloration syntaxique compris. **Mémoire** : empreinte mémoire physique à ce moment, comme dans le Moniteur d’activité.
- Chaque test relance l’app avec les réglages par défaut. Les fichiers de code sont les sources Swift de FlaxEditor répétées jusqu’à la taille voulue ; le texte brut est de la prose générée.
- Au-delà de 3 millions de caractères, FlaxEditor ne colore que le texte autour de la zone visible, au fil du défilement, et au-delà de 5 millions il utilise des expressions régulières au lieu de tree-sitter. CotEditor colore tout le fichier, ce qui explique l’essentiel de l’écart sur les fichiers de code de 10 et 50 Mo.
- Pour reproduire, lancez `benchmarks/run.sh`. Le script mesure des copies des deux apps sous leurs propres identifiants de bundle : vos réglages et documents ouverts ne sont pas touchés. Méthode détaillée dans [benchmarks/README.md](benchmarks/README.md).

## Installation

Nécessite macOS 13 ou ultérieur, et Xcode 16 ou ultérieur pour compiler.

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

`scripts/install.sh` compile une version Release, l’installe dans `/Applications` (ou `~/Applications` si le premier n’est pas accessible en écriture), l’enregistre auprès de Launch Services et l’ouvre. Si FlaxEditor est en cours d’exécution, il lui est d’abord demandé de quitter. Ajoutez `--no-launch` pour ne pas ouvrir l’app.

## Raccourcis clavier

| | |
| --- | --- |
| ⇧⌘P | Palette de commandes |
| ⌘P | Ouverture rapide |
| ⌥⌘O | Ouvrir un dossier |
| ⌘T / ⇧⌘N | Nouvel onglet / Nouvelle fenêtre |
| ⌥⌘S | Tout enregistrer |
| ⇧⌘F | Rechercher dans le dossier |
| ⌘F / ⌥⌘F | Rechercher / Rechercher et remplacer |
| ⌘G / ⇧⌘G | Rechercher le suivant / le précédent |
| ⌘E / ⇧⌘E | Utiliser la sélection pour la recherche / le remplacement |
| ⌥⌘G / ⌥⇧⌘G | Tout rechercher / Sélectionner toutes les correspondances |
| ⌥⇧⌘F | Remplacement multiple |
| ⌘L | Aller à la ligne |
| ⌃6 | Aller au symbole |
| ⌘D | Sélectionner l’occurrence suivante |
| ⌃⌘G | Sélectionner toutes les occurrences |
| ⌃⇧↑ / ⌃⇧↓ | Ajouter un curseur au-dessus / en dessous |
| ⇧⌘L | Diviser la sélection en lignes |
| ⌘/ | Commenter / décommenter |
| ⌘] / ⌘[ | Indenter / Désindenter |
| ⌥⌘↑ / ⌥⌘↓ | Monter / descendre les lignes |
| ⇧⌘D / ⇧⌘K | Dupliquer / supprimer les lignes |
| ⌃⌘J | Joindre les lignes |
| ⌃⇧⌘→ / ⌃⇧⌘← | Étendre / Réduire la sélection |
| ⌃Q | Reformater le paragraphe |
| ⌃M | Aller à la parenthèse correspondante |
| ⌥⌘← / ⌥⌘→ | Replier / Déplier |
| ⌥⌘\| | Filtrer avec une commande shell |
| ⌥Esc | Compléter le mot |
| ⌘} / ⌘{ | Onglet suivant / précédent |
| ⌘1 … ⌘9 | Aller à l’onglet n (⌘9 : le dernier) |
| ⌃Tab | Passer à l’onglet récemment utilisé |
| ⇧⌘T | Rouvrir l’onglet fermé |
| ⌃⌘S | Afficher / masquer la barre latérale |
| ⇧⌘V | Aperçu Markdown : éditeur → côte à côte → aperçu |
| ⌘+ / ⌘- / ⌘0 | Zoom avant / arrière / Taille réelle |

Chaque raccourci peut être modifié dans **Réglages › Raccourcis**.

## Nouveautés

- **1.7.0** Une fenêtre Rechercher et remplacer qui cherche dans tous les documents ouverts, avec groupes nommés et changement de casse dans le remplacement, un historique et une référence des expressions régulières intégrée ; déposez un dossier sur une fenêtre d’édition pour l’ouvrir comme projet
- **1.6.0** Coloration syntaxique incrémentale pendant la frappe, recherche en arrière-plan, et rechargement automatique des fichiers modifiés par d’autres apps
- **1.5.0** Éditeur partagé, comparaison côte à côte, historique des versions, synchronisation iCloud Drive, défilement collant, Mermaid et maths dans l’aperçu Markdown
- **1.4.0** Sept nouvelles langues d’interface : coréen, français, allemand, espagnol, italien, portugais (Brésil) et russe
- **1.3.0** Barre d’outils de l’aperçu pour les polices et le zoom ; l’export PDF la suit
- **1.2.0** Export du Markdown en PDF avec signets des titres, numéros de page et polices personnalisées
- **1.1.0** Aperçu Markdown en vue partagée, défilement synchronisé et coloration du code assortie au thème
- **1.0.2** Hors des fenêtres de projet, l’ouverture rapide ⌘P cherche parmi les onglets ouverts
- **1.0.1** Raccourcis macOS standard : Nouvel onglet, Nouvelle fenêtre, Tout enregistrer, Imprimer, déplacement par sous-mot et plus
- **1.0.0** Première version stable

## Compiler depuis les sources

```sh
# Compiler
xcodebuild -project FlaxEditor.xcodeproj -scheme FlaxEditor -configuration Debug SYMROOT="$PWD/build" build

# Tests unitaires du cœur de l’éditeur (sans compilation Xcode)
cd Packages/EditorCore && swift test

# Vérifier que chaque texte de l’interface est traduit dans chaque langue prise en charge
scripts/check-localizations.py
```

Le projet utilise des groupes synchronisés avec les dossiers : un nouveau fichier source ne demande aucune modification du projet. Les textes de l’interface se trouvent dans le String Catalog `FlaxEditor/Localizable.xcstrings` (langue de développement : anglais).

| Chemin | Contenu |
| --- | --- |
| `FlaxEditor/App` | Délégué de l’app, menu principal, palette de commandes (code uniquement, sans storyboard) |
| `FlaxEditor/Document` | NSDocument et fenêtres à fichier unique |
| `FlaxEditor/Editor` | Vue de texte, marge et repli, barre d’état, coloration, aperçu Markdown et export PDF |
| `FlaxEditor/Find` | Fenêtre Rechercher et remplacer, résultats de Tout rechercher, référence des expressions régulières, panneau Remplacement multiple |
| `FlaxEditor/Project` | Fenêtre de projet : arborescence, onglets, ouverture rapide, recherche dans le dossier |
| `FlaxEditor/Settings` | Fenêtre et panneaux des Réglages |
| `Packages/EditorCore` | Paquet Swift indépendant de l’interface, avec tests unitaires : définitions de syntaxe et requêtes tree-sitter, thèmes, opérations sur les lignes, curseurs multiples, extraits, complétion, remplacement multiple, transformations de texte, Markdown vers HTML |
| `design/` | Image source de l’icône et son générateur |

## Licence

FlaxEditor est publié sous la [licence MIT](LICENSE). Les thèmes intégrés sont adaptés d’autres projets ; tree-sitter, SwiftTreeSitter, les grammaires des langages, swift-markdown et cmark-gfm sont utilisés sous leurs licences MIT, BSD et Apache 2.0 ; voir [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
