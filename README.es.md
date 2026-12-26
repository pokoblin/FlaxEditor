<p align="center">
  <img src="design/AppIcon-1024.png" width="144" alt="FlaxEditor">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">
  Un editor de texto nativo para macOS, pequeño y rápido.<br>
  Hecho para notas, Markdown y texto sin formato, con cada comando a una tecla de distancia.
</p>

<p align="center">
  <a href="https://github.com/pokoblin/FlaxEditor/releases/latest"><b>Descargar</b></a>
  &nbsp;·&nbsp; <a href="#funciones">Funciones</a>
  &nbsp;·&nbsp; <a href="#atajos-de-teclado">Atajos de teclado</a>
  &nbsp;·&nbsp; <a href="#compilar-desde-el-código-fuente">Compilar</a>
</p>

<p align="center">
  <sub><a href="README.md">English</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.zh-TW.md">繁體中文</a> · <a href="README.ko.md">한국어</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <b>Español</b> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.ru.md">Русский</a></sub>
</p>

<p align="center">
  <img src="docs/screenshots/bloom-dark.png" width="980" alt="Una nota de viaje en Markdown junto a su previsualización en vivo, con el tema Flax Bloom Dark">
</p>

<h3 align="center">Escribe Markdown y ve la página</h3>

<p align="center">
  La previsualización se actualiza mientras escribes y se desplaza contigo.<br>
  Incluye tablas, listas de tareas, diagramas Mermaid y fórmulas, y todo se exporta a PDF.
</p>

<p align="center">
  <img src="docs/screenshots/bloom-light.png" width="980" alt="Un itinerario en texto sin formato con cinco cursores, uno en cada «to confirm», con el tema Flax Bloom Light">
</p>

<h3 align="center">Cámbialo todo de una vez</h3>

<p align="center">
  Pon un cursor en cada aparición, o arrastra para seleccionar una columna, y escribe una sola vez.<br>
  Ordena, limpia y convierte bloques enteros de texto desde el menú Texto.
</p>

## Funciones

<table>
  <tr>
    <td width="50%" valign="top">
      <b>Edición</b><br>
      Varios cursores, selección en columna, fragmentos, autocompletado de palabras, plegado de código y párrafos reajustados al ancho que elijas.
    </td>
    <td width="50%" valign="top">
      <b>Buscar y reemplazar</b><br>
      Expresiones regulares con grupos con nombre y conversión de mayúsculas, en el documento, todos los archivos abiertos o una carpeta entera.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Herramientas de texto</b><br>
      Ordena, filtra, numera y elimina líneas duplicadas. Convierte formas Unicode, URL, Base64, entidades HTML, JSON y XML.
    </td>
    <td valign="top">
      <b>Carpetas y pestañas</b><br>
      Árbol de archivos, apertura rápida, esquema y editor dividido, con marcas de cambios de Git opcionales.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Sal cuando quieras</b><br>
      ⌘Q nunca pregunta si quieres guardar. Al volver a abrir recuperas ventanas, pestañas y cambios sin guardar.
    </td>
    <td valign="top">
      <b>Cualquier archivo</b><br>
      39 lenguajes resaltados, detección de codificaciones de Asia oriental, compatibilidad con <code>.editorconfig</code> y archivos grandes siempre fluidos.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>A tu gusto</b><br>
      Flax Bloom sigue el modo claro u oscuro del sistema. Elige entre 20 temas o escribe el tuyo en JSON.
    </td>
    <td valign="top">
      <b>Como en casa en el Mac</b><br>
      AppKit puro, interfaz en 11 idiomas, sincronización opcional con iCloud Drive y el comando <code>flax</code> para la terminal.
    </td>
  </tr>
</table>

## Instalación

Descarga el DMG de la [última versión](https://github.com/pokoblin/FlaxEditor/releases/latest) y arrastra FlaxEditor a Aplicaciones. Requiere macOS 13 o posterior, con chip de Apple o Intel.

## Atajos de teclado

<table>
  <tr>
    <td width="15%" align="right">⇧⌘P</td>
    <td width="35%">Paleta de comandos</td>
    <td width="15%" align="right">⌘D</td>
    <td width="35%">Seleccionar siguiente aparición</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘P</td>
    <td width="35%">Apertura rápida</td>
    <td width="15%" align="right">⌃⌘G</td>
    <td width="35%">Seleccionar todas las apariciones</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘F</td>
    <td width="35%">Buscar</td>
    <td width="15%" align="right">⌥ arrastrar</td>
    <td width="35%">Selección en columna</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌥⌘F</td>
    <td width="35%">Buscar y reemplazar</td>
    <td width="15%" align="right">⌥⌘↑ / ⌥⌘↓</td>
    <td width="35%">Mover líneas</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘F</td>
    <td width="35%">Buscar en la carpeta</td>
    <td width="15%" align="right">⌃Q</td>
    <td width="35%">Reajustar párrafo</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘V</td>
    <td width="35%">Previsualización de Markdown</td>
    <td width="15%" align="right">⇧⌘T</td>
    <td width="35%">Reabrir pestaña cerrada</td>
  </tr>
</table>

La paleta de comandos muestra cada comando con su atajo. Cámbialos en **Ajustes › Atajos**.

## Compilar desde el código fuente

Con Xcode 16 o posterior:

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

El script compila una versión Release, la instala en `/Applications` y la abre. El núcleo, independiente de la interfaz, es un paquete de Swift con sus propias pruebas: `cd Packages/EditorCore && swift test`.

## Licencia

[MIT](LICENSE). Los temas, gramáticas y bibliotecas incluidos figuran en [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
