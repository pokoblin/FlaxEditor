<p align="center">
  <img src="design/AppIcon-1024.png" width="144" alt="FlaxEditor">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">
  Небольшой, быстрый, нативный текстовый редактор для macOS.<br>
  Для заметок, Markdown и простого текста, и любая команда под рукой на клавиатуре.
</p>

<p align="center">
  <a href="https://github.com/pokoblin/FlaxEditor/releases/latest"><b>Скачать</b></a>
  &nbsp;·&nbsp; <a href="#возможности">Возможности</a>
  &nbsp;·&nbsp; <a href="#сочетания-клавиш">Сочетания клавиш</a>
  &nbsp;·&nbsp; <a href="#сборка-из-исходного-кода">Сборка</a>
</p>

<p align="center">
  <sub><a href="README.md">English</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.zh-TW.md">繁體中文</a> · <a href="README.ko.md">한국어</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.es.md">Español</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <b>Русский</b></sub>
</p>

<p align="center">
  <img src="docs/screenshots/bloom-dark.png" width="980" alt="Путевая заметка в Markdown рядом с живым просмотром, тема Flax Bloom Dark">
</p>

<h3 align="center">Пишите в Markdown и сразу видьте страницу</h3>

<p align="center">
  Просмотр обновляется по мере ввода и прокручивается вместе с текстом.<br>
  Таблицы, списки задач, диаграммы Mermaid и формулы уже встроены, и всё экспортируется в PDF.
</p>

<p align="center">
  <img src="docs/screenshots/bloom-light.png" width="980" alt="План поездки в простом тексте с пятью курсорами, по одному на каждом «to confirm», тема Flax Bloom Light">
</p>

<h3 align="center">Меняйте всё сразу</h3>

<p align="center">
  Поставьте курсор на каждое вхождение или выделите столбец и введите текст один раз.<br>
  Сортируйте, очищайте и преобразуйте целые блоки текста из меню «Текст».
</p>

## Возможности

<table>
  <tr>
    <td width="50%" valign="top">
      <b>Редактирование</b><br>
      Несколько курсоров, выделение столбцом, сниппеты, автодополнение слов, сворачивание кода и переформатирование абзацев под заданную ширину.
    </td>
    <td width="50%" valign="top">
      <b>Поиск и замена</b><br>
      Регулярные выражения с именованными группами и сменой регистра: в документе, во всех открытых файлах или в целой папке.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Работа с текстом</b><br>
      Сортировка, фильтрация и нумерация строк, удаление повторов. Преобразование форм Unicode, URL, Base64, HTML-сущностей, JSON и XML.
    </td>
    <td valign="top">
      <b>Папки и вкладки</b><br>
      Дерево файлов, быстрое открытие, структура документа и разделённый редактор, а при желании и метки изменений Git.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>Выходите когда угодно</b><br>
      ⌘Q никогда не спрашивает о сохранении. При следующем запуске вернутся все окна, вкладки и несохранённые изменения.
    </td>
    <td valign="top">
      <b>Любые файлы</b><br>
      Подсветка 39 языков, распознавание восточноазиатских кодировок, поддержка <code>.editorconfig</code> и плавная работа с большими файлами.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>На ваш вкус</b><br>
      Flax Bloom следует светлому и тёмному оформлению системы. Выберите одну из 20 тем или напишите свою в JSON.
    </td>
    <td valign="top">
      <b>Как дома на Mac</b><br>
      Чистый AppKit, интерфейс на 11 языках, необязательная синхронизация через iCloud Drive и команда <code>flax</code> для терминала.
    </td>
  </tr>
</table>

## Установка

Скачайте DMG из [последнего выпуска](https://github.com/pokoblin/FlaxEditor/releases/latest) и перетащите FlaxEditor в «Программы». Нужна macOS 13 или новее, на чипе Apple или Intel.

## Сочетания клавиш

<table>
  <tr>
    <td width="15%" align="right">⇧⌘P</td>
    <td width="35%">Палитра команд</td>
    <td width="15%" align="right">⌘D</td>
    <td width="35%">Выбрать следующее вхождение</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘P</td>
    <td width="35%">Быстрое открытие</td>
    <td width="15%" align="right">⌃⌘G</td>
    <td width="35%">Выбрать все вхождения</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘F</td>
    <td width="35%">Найти</td>
    <td width="15%" align="right">⌥ + перетаскивание</td>
    <td width="35%">Выделение столбцом</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌥⌘F</td>
    <td width="35%">Найти и заменить</td>
    <td width="15%" align="right">⌥⌘↑ / ⌥⌘↓</td>
    <td width="35%">Переместить строки</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘F</td>
    <td width="35%">Найти в папке</td>
    <td width="15%" align="right">⌃Q</td>
    <td width="35%">Переформатировать абзац</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘V</td>
    <td width="35%">Просмотр Markdown</td>
    <td width="15%" align="right">⇧⌘T</td>
    <td width="35%">Снова открыть закрытую вкладку</td>
  </tr>
</table>

В палитре команд перечислены все команды с их сочетаниями клавиш. Изменить их можно в разделе **Настройки › Сочетания клавиш**.

## Сборка из исходного кода

В Xcode 16 или новее:

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

Скрипт собирает версию Release, устанавливает её в `/Applications` и открывает. Ядро, не зависящее от интерфейса, — это пакет Swift с собственными тестами: `cd Packages/EditorCore && swift test`.

## Лицензия

[MIT](LICENSE). Встроенные темы, грамматики и библиотеки перечислены в [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
