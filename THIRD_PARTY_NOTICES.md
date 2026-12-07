# Third-Party Notices

FlaxEditor contains no source code copied from other projects.

## Color themes

The bundled color themes (`Packages/EditorCore/Sources/EditorCore/Themes/*.json`) use the publicly published palette
values of the projects below, remapped to FlaxEditor's color keys. None of these projects' source files are included.
Copyright of each palette belongs to its original authors.

| Theme | Source | License |
| --- | --- | --- |
| One Dark / One Light | Atom one-dark-syntax / one-light-syntax (GitHub Inc.) | MIT |
| Dracula | Dracula Theme (draculatheme.com) | MIT |
| Monokai | Monokai palette by Wimer Hazenberg (widely used color values) | Color values only |
| Nord | Nord by Arctic Ice Studio / Sven Greb | MIT |
| Tokyo Night | enkia / tokyo-night-vscode-theme | MIT |
| Gruvbox Dark | gruvbox by Pavel Pertsev (morhetz) | MIT |
| Catppuccin Mocha / Latte | Catppuccin | MIT |
| Solarized Dark / Light | Solarized by Ethan Schoonover | MIT |
| GitHub Dark / Light | GitHub Primer Primitives, github-vscode-theme | MIT |
| Classic Light | FlaxEditor's own values (in the style of classic IDE light themes) | — |

The MIT License permits use, copying, modification and distribution provided the copyright and permission notices
are kept; the software is provided "as is", without warranty of any kind.

## Behavior references

Some features follow the documented behavior of other editors, such as CotEditor's rule for highlighting other
instances of the selected text (only when the selection is a whole word). These were reimplemented from the
described behavior; no code was taken from those projects.
