<p align="center">
  <img src="design/AppIcon-1024.png" width="144" alt="FlaxEditor">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">
  Un éditeur de texte natif pour macOS, petit et rapide.<br>
  Conçu pour les notes, le Markdown et le texte brut, avec chaque commande à portée de clavier.
</p>

<p align="center">
  <a href="https://github.com/pokoblin/FlaxEditor/releases/latest"><b>Télécharger</b></a>
  &nbsp;·&nbsp; <a href="#fonctionnalités">Fonctionnalités</a>
  &nbsp;·&nbsp; <a href="#raccourcis-clavier">Raccourcis clavier</a>
  &nbsp;·&nbsp; <a href="#compiler-depuis-les-sources">Compiler</a>
</p>

<p align="center">
  <sub><a href="README.md">English</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.zh-TW.md">繁體中文</a> · <a href="README.ko.md">한국어</a> · <b>Français</b> · <a href="README.de.md">Deutsch</a> · <a href="README.es.md">Español</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.ru.md">Русский</a></sub>
</p>

<p align="center">
  <img src="docs/screenshots/bloom-dark.png" width="980" alt="Une note de voyage en Markdown à côté de son aperçu en direct, avec le thème Flax Bloom Dark">
</p>

<h3 align="center">Écrivez en Markdown, voyez la page</h3>

<p align="center">
  L’aperçu suit votre saisie et défile avec vous.<br>
  Tableaux, listes de tâches, diagrammes Mermaid et formules sont pris en charge, et tout s’exporte en PDF.
</p>

<p align="center">
  <img src="docs/screenshots/bloom-light.png" width="980" alt="Un itinéraire en texte brut avec cinq curseurs, un sur chaque « to confirm », avec le thème Flax Bloom Light">
</p>

<h3 align="center">Modifiez tout en une seule fois</h3>

<p align="center">
  Placez un curseur sur chaque occurrence, ou sélectionnez une colonne, et ne tapez qu’une fois.<br>
  Triez, nettoyez et convertissez des blocs de texte entiers depuis le menu Texte.
</p>

## Fonctionnalités

<table>
  <tr>
    <td width="50%" valign="top">
      <b>Édition</b><br>
      Curseurs multiples, sélection en colonne, extraits, complétion des mots, repli du code et paragraphes reformatés à la largeur voulue.
    </td>
    <td width="50%" valign="top">
      <b>Rechercher et remplacer</b><br>
      Expressions régulières avec groupes nommés et conversion de casse, dans le document, tous les fichiers ouverts ou un dossier entier.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Outils de texte</b><br>
      Triez, filtrez, numérotez et dédoublonnez les lignes. Convertissez formes Unicode, URL, Base64, entités HTML, JSON et XML.
    </td>
    <td valign="top">
      <b>Dossiers et onglets</b><br>
      Arborescence, ouverture rapide, plan et éditeur scindé, avec des repères de modifications Git en option.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Quittez quand vous voulez</b><br>
      ⌘Q ne demande jamais d’enregistrer. Au prochain lancement, vous retrouvez fenêtres, onglets et modifications non enregistrées.
    </td>
    <td valign="top">
      <b>Tous vos fichiers</b><br>
      39 langages colorés, encodages d’Asie de l’Est détectés, <code>.editorconfig</code> respecté et gros fichiers toujours fluides.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>À votre goût</b><br>
      Flax Bloom suit le mode clair ou sombre du système. Choisissez parmi 20 thèmes ou écrivez le vôtre en JSON.
    </td>
    <td valign="top">
      <b>Chez lui sur le Mac</b><br>
      Pur AppKit, interface en 11 langues, synchronisation iCloud Drive en option et commande <code>flax</code> pour le terminal.
    </td>
  </tr>
</table>

## Installation

Téléchargez le DMG de la [dernière version](https://github.com/pokoblin/FlaxEditor/releases/latest) et glissez FlaxEditor dans Applications. Nécessite macOS 13 ou ultérieur, sur puce Apple ou Intel.

## Raccourcis clavier

<table>
  <tr>
    <td width="15%" align="right">⇧⌘P</td>
    <td width="35%">Palette de commandes</td>
    <td width="15%" align="right">⌘D</td>
    <td width="35%">Sélectionner l’occurrence suivante</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘P</td>
    <td width="35%">Ouverture rapide</td>
    <td width="15%" align="right">⌃⌘G</td>
    <td width="35%">Sélectionner toutes les occurrences</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘F</td>
    <td width="35%">Rechercher</td>
    <td width="15%" align="right">⌥ glisser</td>
    <td width="35%">Sélection en colonne</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌥⌘F</td>
    <td width="35%">Rechercher et remplacer</td>
    <td width="15%" align="right">⌥⌘↑ / ⌥⌘↓</td>
    <td width="35%">Déplacer les lignes</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘F</td>
    <td width="35%">Rechercher dans le dossier</td>
    <td width="15%" align="right">⌃Q</td>
    <td width="35%">Reformater le paragraphe</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘V</td>
    <td width="35%">Aperçu Markdown</td>
    <td width="15%" align="right">⇧⌘T</td>
    <td width="35%">Rouvrir l’onglet fermé</td>
  </tr>
</table>

La palette de commandes affiche chaque commande avec son raccourci. Modifiez-les dans **Réglages › Raccourcis**.

## Compiler depuis les sources

Avec Xcode 16 ou ultérieur :

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

Le script compile une version Release, l’installe dans `/Applications` et l’ouvre. Le cœur, indépendant de l’interface, est un paquet Swift doté de ses propres tests : `cd Packages/EditorCore && swift test`.

## Licence

[MIT](LICENSE). Les thèmes, grammaires et bibliothèques inclus sont listés dans [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
