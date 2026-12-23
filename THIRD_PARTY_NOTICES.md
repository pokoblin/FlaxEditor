# Third-Party Notices

FlaxEditor's own source code is original. The tree-sitter and Markdown libraries below are linked as Swift packages,
and the tree-sitter highlight query files are bundled with the app.

## tree-sitter

Syntax highlighting for 15 languages uses [tree-sitter](https://tree-sitter.github.io/) through
[SwiftTreeSitter](https://github.com/ChimeHQ/SwiftTreeSitter). The libraries and grammars are fetched by Swift Package
Manager at the exact versions below and compiled into the app.

| Package | Version | Copyright | License |
| --- | --- | --- | --- |
| [ChimeHQ/SwiftTreeSitter](https://github.com/ChimeHQ/SwiftTreeSitter) (SwiftTreeSitter, SwiftTreeSitterLayer) | 0.25.0 | Copyright (c) 2021, Chime | BSD 3-Clause |
| [tree-sitter/tree-sitter](https://github.com/tree-sitter/tree-sitter) (runtime) | 0.25.10 | Copyright (c) 2018-2024 Max Brunsfeld | MIT |
| [alex-pinkus/tree-sitter-swift](https://github.com/alex-pinkus/tree-sitter-swift) | 0.7.4-with-generated-files | Copyright (c) 2021 alex-pinkus | MIT |
| [tree-sitter/tree-sitter-python](https://github.com/tree-sitter/tree-sitter-python) | 0.23.6 | Copyright (c) 2016 Max Brunsfeld | MIT |
| [tree-sitter/tree-sitter-javascript](https://github.com/tree-sitter/tree-sitter-javascript) | 0.23.1 | Copyright (c) 2014 Max Brunsfeld | MIT |
| [tree-sitter/tree-sitter-typescript](https://github.com/tree-sitter/tree-sitter-typescript) (TypeScript, TSX) | 0.23.2 | Copyright (c) 2017 Max Brunsfeld | MIT |
| [tree-sitter/tree-sitter-json](https://github.com/tree-sitter/tree-sitter-json) | 0.24.8 | Copyright (c) 2014 Max Brunsfeld | MIT |
| [tree-sitter/tree-sitter-go](https://github.com/tree-sitter/tree-sitter-go) | 0.25.0 | Copyright (c) 2014 Max Brunsfeld | MIT |
| [tree-sitter/tree-sitter-rust](https://github.com/tree-sitter/tree-sitter-rust) | 0.24.2 | Copyright (c) 2017 Maxim Sokolov | MIT |
| [tree-sitter/tree-sitter-c](https://github.com/tree-sitter/tree-sitter-c) | 0.24.2 | Copyright (c) 2014 Max Brunsfeld | MIT |
| [tree-sitter/tree-sitter-cpp](https://github.com/tree-sitter/tree-sitter-cpp) | 0.23.4 | Copyright (c) 2014 Max Brunsfeld | MIT |
| [tree-sitter/tree-sitter-bash](https://github.com/tree-sitter/tree-sitter-bash) | 0.25.1 | Copyright (c) 2017 Max Brunsfeld | MIT |
| [tree-sitter-grammars/tree-sitter-markdown](https://github.com/tree-sitter-grammars/tree-sitter-markdown) (block, inline) | 0.5.4 | Copyright (c) 2021 Matthias Deiml | MIT |
| [tree-sitter/tree-sitter-html](https://github.com/tree-sitter/tree-sitter-html) | 0.23.2 | Copyright (c) 2014 Max Brunsfeld | MIT |
| [tree-sitter/tree-sitter-css](https://github.com/tree-sitter/tree-sitter-css) | 0.23.2 | Copyright (c) 2018 Max Brunsfeld | MIT |
| [tree-sitter/tree-sitter-scala](https://github.com/tree-sitter/tree-sitter-scala) | 0.26.14 | Copyright (c) 2018 Max Brunsfeld and GitHub | MIT |
| [tree-sitter-grammars/tree-sitter-yaml](https://github.com/tree-sitter-grammars/tree-sitter-yaml) | 0.7.0 | Copyright (c) 2024 tree-sitter-grammars contributors, (c) 2019-2021 Ika | MIT |

### Query files

`Packages/EditorCore/Sources/EditorCore/TreeSitter/<language>/highlights.scm` and `injections.scm` are copied from the
grammar repositories above; the first lines of each file name the repository, tag and path it came from. Some files
concatenate several upstream files (JavaScript = JavaScript + JSX + parameters; TypeScript and TSX = JavaScript (+ JSX)
+ TypeScript; C++ = C 0.23.6 + C++). FlaxEditor applies the later of two captures on the same range, so a few patterns
were reordered or added, each marked with a `FlaxEditor:` comment:

- Go: the generic identifier captures moved to the top
- JSON: the object key capture moved to the end
- HTML: added `(quoted_attribute_value) @string`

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
| Flax Graphite Dark / Light, Flax Bloom Dark / Light | FlaxEditor's own values | — |
| Classic Light | FlaxEditor's own values (in the style of classic IDE light themes) | — |

The MIT and BSD 3-Clause licenses permit use, copying, modification and distribution provided the copyright and permission notices
are kept; the software is provided "as is", without warranty of any kind.

## Markdown

The Markdown preview parses documents with swift-markdown, which wraps GitHub's fork of cmark. Both are fetched by Swift
Package Manager and compiled into the app; the HTML output is FlaxEditor's own.

| Package | Version | Copyright | License |
| --- | --- | --- | --- |
| [swiftlang/swift-markdown](https://github.com/swiftlang/swift-markdown) | 0.9.0 | Copyright (c) 2021-2023 Apple Inc. and the Swift project authors | Apache 2.0 with Runtime Library Exception |
| [swiftlang/swift-cmark](https://github.com/swiftlang/swift-cmark) (cmark-gfm) | 0.9.0 | Copyright (c) 2014, John MacFarlane | BSD 2-Clause (see its COPYING for bundled components) |

The full Apache License 2.0 text is at <https://www.apache.org/licenses/LICENSE-2.0>, and the Runtime Library
Exception at <https://swift.org/LICENSE.txt>.

## Behavior references

Some features follow the documented behavior of other editors, such as CotEditor's rule for highlighting other
instances of the selected text (only when the selection is a whole word). These were reimplemented from the
described behavior; no code was taken from those projects.

## License texts

Each MIT-licensed package above is distributed under the following terms, with its own copyright line from the table.

```
Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

SwiftTreeSitter:

```
BSD 3-Clause License

Copyright (c) 2021, Chime
All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice, this
   list of conditions and the following disclaimer.

2. Redistributions in binary form must reproduce the above copyright notice,
   this list of conditions and the following disclaimer in the documentation
   and/or other materials provided with the distribution.

3. Neither the name of the copyright holder nor the names of its
   contributors may be used to endorse or promote products derived from
   this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE
FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY,
OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```
