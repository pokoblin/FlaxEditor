<p align="center">
  <img src="design/AppIcon-1024.png" width="144" alt="FlaxEditor">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">
  Um editor de texto nativo para macOS, pequeno e rápido.<br>
  Feito para notas, Markdown e texto simples, com cada comando ao alcance do teclado.
</p>

<p align="center">
  <a href="https://github.com/pokoblin/FlaxEditor/releases/latest"><b>Baixar</b></a>
  &nbsp;·&nbsp; <a href="#recursos">Recursos</a>
  &nbsp;·&nbsp; <a href="#atalhos-de-teclado">Atalhos de teclado</a>
  &nbsp;·&nbsp; <a href="#compilar-a-partir-do-código-fonte">Compilar</a>
</p>

<p align="center">
  <sub><a href="README.md">English</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.zh-TW.md">繁體中文</a> · <a href="README.ko.md">한국어</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.es.md">Español</a> · <a href="README.it.md">Italiano</a> · <b>Português (Brasil)</b> · <a href="README.ru.md">Русский</a></sub>
</p>

<p align="center">
  <img src="docs/screenshots/bloom-dark.png" width="980" alt="Uma nota de viagem em Markdown ao lado da pré-visualização ao vivo, no tema Flax Bloom Dark">
</p>

<h3 align="center">Escreva Markdown, veja a página</h3>

<p align="center">
  A pré-visualização acompanha o que você digita e rola junto.<br>
  Tabelas, listas de tarefas, diagramas Mermaid e fórmulas já vêm incluídos, e tudo pode ser exportado em PDF.
</p>

<p align="center">
  <img src="docs/screenshots/bloom-light.png" width="980" alt="Um roteiro em texto simples com cinco cursores, um em cada “to confirm”, no tema Flax Bloom Light">
</p>

<h3 align="center">Mude tudo de uma vez</h3>

<p align="center">
  Coloque um cursor em cada ocorrência, ou arraste para selecionar uma coluna, e digite uma vez só.<br>
  Ordene, limpe e converta blocos inteiros de texto pelo menu Texto.
</p>

## Recursos

<table>
  <tr>
    <td width="50%" valign="top">
      <b>Edição</b><br>
      Vários cursores, seleção em coluna, snippets, autocompletar palavras, dobra de código e parágrafos reajustados à largura escolhida.
    </td>
    <td width="50%" valign="top">
      <b>Buscar e substituir</b><br>
      Expressões regulares com grupos nomeados e conversão de maiúsculas e minúsculas, no documento, em todos os arquivos abertos ou em uma pasta inteira.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Ferramentas de texto</b><br>
      Ordene, filtre, numere linhas e remova duplicadas. Converta formas Unicode, URL, Base64, entidades HTML, JSON e XML.
    </td>
    <td valign="top">
      <b>Pastas e abas</b><br>
      Árvore de arquivos, abertura rápida, estrutura e editor dividido, com marcadores opcionais de alterações do Git.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Saia quando quiser</b><br>
      ⌘Q nunca pergunta se você quer salvar. Na próxima vez, janelas, abas e alterações não salvas estão de volta.
    </td>
    <td valign="top">
      <b>Qualquer arquivo</b><br>
      39 linguagens destacadas, codificações do Leste Asiático detectadas, suporte a <code>.editorconfig</code> e arquivos grandes sempre fluidos.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Do seu jeito</b><br>
      O Flax Bloom acompanha o modo claro ou escuro do sistema. Escolha entre 20 temas ou escreva o seu em JSON.
    </td>
    <td valign="top">
      <b>Em casa no Mac</b><br>
      AppKit puro, interface em 11 idiomas, sincronização opcional pelo iCloud Drive e o comando <code>flax</code> para o terminal.
    </td>
  </tr>
</table>

## Instalação

Baixe o DMG da [versão mais recente](https://github.com/pokoblin/FlaxEditor/releases/latest) e arraste o FlaxEditor para Aplicativos. Requer macOS 13 ou posterior, com chip Apple ou Intel.

## Atalhos de teclado

<table>
  <tr>
    <td width="15%" align="right">⇧⌘P</td>
    <td width="35%">Paleta de Comandos</td>
    <td width="15%" align="right">⌘D</td>
    <td width="35%">Selecionar Próxima Ocorrência</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘P</td>
    <td width="35%">Abertura Rápida</td>
    <td width="15%" align="right">⌃⌘G</td>
    <td width="35%">Selecionar Todas as Ocorrências</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘F</td>
    <td width="35%">Buscar</td>
    <td width="15%" align="right">⌥ arrastar</td>
    <td width="35%">Seleção em coluna</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌥⌘F</td>
    <td width="35%">Buscar e Substituir</td>
    <td width="15%" align="right">⌥⌘↑ / ⌥⌘↓</td>
    <td width="35%">Mover linhas</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘F</td>
    <td width="35%">Buscar na Pasta</td>
    <td width="15%" align="right">⌃Q</td>
    <td width="35%">Reajustar Parágrafo</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘V</td>
    <td width="35%">Pré-visualização do Markdown</td>
    <td width="15%" align="right">⇧⌘T</td>
    <td width="35%">Reabrir Aba Fechada</td>
  </tr>
</table>

A paleta de comandos mostra cada comando com seu atalho. Altere qualquer um em **Ajustes › Atalhos**.

## Compilar a partir do código-fonte

Com o Xcode 16 ou posterior:

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

O script compila uma versão Release, instala em `/Applications` e abre o app. O núcleo, independente da interface, é um pacote Swift com seus próprios testes: `cd Packages/EditorCore && swift test`.

## Licença

[MIT](LICENSE). Os temas, gramáticas e bibliotecas incluídos estão listados em [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
