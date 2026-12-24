<p align="center">
  <img src="design/AppIcon-1024.png" width="144" alt="FlaxEditor">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">
  macOS のための、小さくて速いネイティブなテキストエディタ。<br>
  メモも、Markdown も、プレーンテキストも、コードも。すべてのコマンドをキーボードから。
</p>

<p align="center">
  <a href="https://github.com/pokoblin/FlaxEditor/releases/latest"><b>ダウンロード</b></a>
  &nbsp;·&nbsp; <a href="#機能">機能</a>
  &nbsp;·&nbsp; <a href="#キーボードショートカット">キーボードショートカット</a>
  &nbsp;·&nbsp; <a href="#ソースからビルド">ビルド</a>
</p>

<p align="center">
  <sub><a href="README.md">English</a> · <b>日本語</b> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.zh-TW.md">繁體中文</a> · <a href="README.ko.md">한국어</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.es.md">Español</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.ru.md">Русский</a></sub>
</p>

<p align="center">
  <img src="docs/screenshots/bloom-dark.png" width="980" alt="Flax Bloom Dark テーマで、Markdown の旅行メモとライブプレビューを並べて表示">
</p>

<h3 align="center">Markdown を書くと、ページが見える</h3>

<p align="center">
  入力に合わせてプレビューが更新され、スクロールも連動します。<br>
  表、タスクリスト、Mermaid の図、数式に対応し、そのまま PDF に書き出せます。
</p>

<p align="center">
  <img src="docs/screenshots/bloom-light.png" width="980" alt="Flax Bloom Light テーマで、プレーンテキストの旅程にある 5 か所の「to confirm」をすべて選択">
</p>

<h3 align="center">まとめて一度に書き換える</h3>

<p align="center">
  一致する箇所すべてにカーソルを置くか、ドラッグで矩形選択して、入力は一度だけ。<br>
  並べ替え、整理、変換は「テキスト」メニューからまとめて行えます。
</p>

## 機能

<table>
  <tr>
    <td width="50%" valign="top">
      <b>編集</b><br>
      マルチカーソル、矩形選択、スニペット、単語補完、コードの折りたたみ、指定した幅での段落の再整形。
    </td>
    <td width="50%" valign="top">
      <b>検索と置換</b><br>
      名前付きグループと大文字・小文字の変換に対応した正規表現で、書類内、開いているすべてのファイル、フォルダ全体を検索。
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>テキストツール</b><br>
      行の並べ替え、抽出、番号付け、重複の削除。Unicode 正規化、URL、Base64、HTML エンティティ、JSON、XML の変換。
    </td>
    <td valign="top">
      <b>フォルダとタブ</b><br>
      ファイルツリー、クイックオープン、アウトライン、エディタの分割。Git の変更マーカーも表示できます。
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>いつでも終了</b><br>
      ⌘Q で保存を確認されることはありません。次に起動すると、ウインドウもタブも未保存の変更も元どおりです。
    </td>
    <td valign="top">
      <b>どんなファイルでも</b><br>
      39 言語のハイライト、東アジアの文字コードの検出、<code>.editorconfig</code> に対応。大きなファイルでも快適に動きます。
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>好みの見た目</b><br>
      Flax Bloom がシステムのライト / ダークに合わせて切り替わります。20 種類のテーマから選ぶことも、JSON で自作することもできます。
    </td>
    <td valign="top">
      <b>Mac になじむ</b><br>
      純粋な AppKit 製。11 言語の表示、iCloud Drive での同期（任意）、ターミナル用の <code>flax</code> コマンド。
    </td>
  </tr>
</table>

## インストール

[最新リリース](https://github.com/pokoblin/FlaxEditor/releases/latest)から DMG をダウンロードし、FlaxEditor を「アプリケーション」にドラッグします。macOS 13 以降が必要です。Apple シリコンと Intel の両方に対応しています。

## キーボードショートカット

<table>
  <tr>
    <td width="15%" align="right">⇧⌘P</td>
    <td width="35%">コマンドパレット</td>
    <td width="15%" align="right">⌘D</td>
    <td width="35%">次の同じ項目を選択</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘P</td>
    <td width="35%">クイックオープン</td>
    <td width="15%" align="right">⌃⌘G</td>
    <td width="35%">同じ項目をすべて選択</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘F</td>
    <td width="35%">検索</td>
    <td width="15%" align="right">⌥ ドラッグ</td>
    <td width="35%">矩形選択</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌥⌘F</td>
    <td width="35%">検索と置換</td>
    <td width="15%" align="right">⌥⌘↑ / ⌥⌘↓</td>
    <td width="35%">行を上 / 下へ移動</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘F</td>
    <td width="35%">フォルダ内を検索</td>
    <td width="15%" align="right">⌃Q</td>
    <td width="35%">段落を再整形</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘V</td>
    <td width="35%">Markdown プレビュー</td>
    <td width="15%" align="right">⇧⌘T</td>
    <td width="35%">閉じたタブを再度開く</td>
  </tr>
</table>

コマンドパレットには、すべてのコマンドとそのショートカットが並びます。**設定 › ショートカット** で自由に変更できます。

## ソースからビルド

Xcode 16 以降で：

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

Release 版をビルドして `/Applications` にインストールし、起動します。UI に依存しないコア部分は、独自のテストを持つ Swift パッケージです：`cd Packages/EditorCore && swift test`

## ライセンス

[MIT](LICENSE)。内蔵のテーマ、文法、ライブラリの一覧は [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) にあります。
