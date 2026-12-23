<p align="center">
  <img src="design/AppIcon-1024.png" width="128" alt="Icono de FlaxEditor">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">Un editor de texto ligero y nativo para macOS, creado con AppKit.</p>

<p align="center">
  <a href="README.md">English</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.zh-TW.md">繁體中文</a> · <a href="README.ko.md">한국어</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <b>Español</b> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.ru.md">Русский</a>
</p>

![Ventana de proyecto con el tema Tokyo Night: árbol de archivos, pestañas y resaltado tree-sitter de un archivo Swift](docs/screenshots/project.png)

FlaxEditor es un editor pequeño y rápido para código y texto sin formato. Abre archivos sueltos o carpetas enteras, resalta 39 lenguajes (16 de ellos con tree-sitter), previsualiza Markdown y lo exporta a PDF, y deja cada comando a una pulsación de distancia. Sin Electron, sin plugins, sin servicios en segundo plano.

## Lo más destacado

- **Nativo y ligero.** Solo AppKit y TextKit, y fluido incluso con archivos muy grandes.
- **Resaltado con tree-sitter** para 15 lenguajes, con análisis incremental en cada edición.
- **Varios cursores** y selección en columna, fragmentos, autocompletado de palabras, plegado de código.
- **Previsualización de Markdown** junto al editor, con desplazamiento sincronizado y exportación a PDF.
- **Proyectos**: árbol de archivos, pestañas, apertura rápida con ⌘P, búsqueda en la carpeta, esquema.
- **Ventana Buscar y reemplazar**: expresiones regulares con grupos con nombre y cambio de mayúsculas, en todos los documentos abiertos, con los resultados agrupados por archivo.
- **Herramientas de texto por lotes**: reemplazo múltiple, operaciones de líneas y transformaciones de texto.
- **Sal cuando quieras.** ⌘Q nunca pide guardar; el siguiente inicio restaura cada ventana, pestaña y cambio sin guardar.
- **20 temas**, temas JSON personalizados y una interfaz en 11 idiomas.

## Funciones

### Edición

![Cinco cursores, uno en cada aparición de una palabra](docs/screenshots/multi-cursor.png)

- Varios cursores: ⌘D selecciona la siguiente aparición, ⌃⌘G todas las apariciones, ⌃⇧↑ / ⌃⇧↓ añaden un cursor arriba o abajo, ⌥ y arrastrar crea una selección en columna, ⇧⌘L divide la selección en líneas
- Emparejamiento de paréntesis, cierre automático de pares, sangría inteligente según el lenguaje y plegado de código
- Ampliar / reducir la selección según la sintaxis (⌃⇧⌘→ / ⌃⇧⌘←): palabra, cadena, paréntesis, sentencia, función, en cada cursor
- Escribir una comilla o un paréntesis envuelve la selección; en Markdown también * _ ~
- El desplazamiento fijo mantiene arriba la función, el tipo o el encabezado actual; con un clic se salta allí
- Reajustar párrafo (⌃Q) a un ancho fijo, conservando marcas de comentario, citas y sangría de listas
- Retorno continúa las listas de Markdown: viñetas, números (renumera los siguientes) y casillas de tareas; en un elemento vacío termina la lista
- Resalta las demás apariciones de la palabra seleccionada
- Autocompletado de palabras del documento, palabras clave del lenguaje, otras pestañas abiertas y fragmentos
- Fragmentos con tabulaciones y marcadores enlazados; añade los tuyos en JSON
- Mover, duplicar, eliminar y unir líneas, activar o desactivar comentarios, moverse por subpalabras
- Filtrar la selección con cualquier comando de shell (⌥⌘|)
- Formatear con tu propio comando para cada lenguaje (como `prettier --stdin-filepath {file}`), al guardar con ⌘S o con **Texto › Formatear ahora**: solo se sustituyen las líneas que cambian, así que los cursores y los plegados se mantienen (**Ajustes › Archivos**)

### Resaltado de sintaxis

- tree-sitter para Swift, Python, JavaScript, TypeScript / TSX, JSON, Go, Rust, C, C++, Bash, Markdown, HTML, CSS y YAML: análisis incremental en cada edición, solo se consulta la zona visible, y los lenguajes incrustados se colorean en los bloques de código de Markdown y en `<script>` / `<style>` de HTML; el esquema y el plegado de código también siguen el árbol sintáctico
- Definiciones con expresiones regulares para los demás lenguajes (Java, Kotlin, Objective-C, SQL, XML, Dockerfile, Makefile, C#, PHP, Ruby, Lua, TOML, LaTeX…), para archivos muy grandes y cuando tree-sitter está desactivado en **Ajustes › Sintaxis**
- Añade o sustituye lenguajes con tus propias definiciones JSON y asígnales extensiones

### Previsualización de Markdown y exportación a PDF

![Un README junto a su previsualización en vivo, con una tabla, un diagrama Mermaid, fórmulas y una lista de tareas](docs/screenshots/markdown-preview.png)

- ⇧⌘V alterna un archivo Markdown entre solo editor, editor y previsualización lado a lado, y solo previsualización
- Markdown al estilo de GitHub: tablas, listas de tareas, tachado, avisos y enlaces sueltos; los bloques de código usan el resaltado tree-sitter y los colores del tema del editor
- Se actualiza mientras escribes y reemplaza solo los bloques que cambian; el editor y la previsualización se desplazan juntos
- Seguro por defecto: sin scripts en la página, y las imágenes remotas no se cargan hasta que las actives; las imágenes locales y los enlaces a otros archivos `.md` funcionan
- Una barra de herramientas elige las fuentes del texto y del código y amplía el texto
- **Archivo › Exportar como PDF…** pagina según el tamaño de papel, con marcadores para los encabezados, números de página y enlaces activos
- Pega o arrastra una imagen a un archivo Markdown: se guarda en una carpeta `assets` junto al documento y se enlaza con una ruta relativa

### Proyectos y pestañas

- Abre una carpeta y tendrás un árbol de archivos que sigue los cambios en el disco, el esquema del archivo actual y la búsqueda en la carpeta (⇧⌘F), incluidos los cambios sin guardar
- Suelta una carpeta sobre una ventana del editor para abrirla como proyecto
- Crea, renombra y traslada a la papelera archivos y carpetas desde el árbol de archivos; las pestañas abiertas siguen el cambio de nombre
- La apertura rápida con ⌘P encuentra archivos por coincidencia aproximada; fuera de una ventana de proyecto, busca entre las pestañas abiertas
- Pestañas con modo de previsualización, cambio a la pestaña usada recientemente (⌃Tab) y reapertura de pestañas cerradas (⇧⌘T)
- Cada proyecto recuerda sus pestañas y las posiciones del cursor
- **Visualización › Dividir editor**: un segundo panel a la derecha (⌘\) o debajo (⌥⌘\), con el mismo archivo u otro; las pestañas y el árbol de archivos ofrecen Abrir en la división

### Paleta de comandos

- ⇧⌘P lista todos los comandos de los menús con su atajo; escribe unas letras para ejecutar cualquiera
- Ir al símbolo (⌃6) e Ir a la línea (⌘L, también `línea:columna`)

### Buscar y reemplazar

![Ventana Buscar y reemplazar buscando en todos los documentos abiertos, con los resultados de Buscar todo agrupados por archivo](docs/screenshots/find-replace.png)

- Una ventana flotante Buscar y reemplazar (⌘F, ⌥⌘F) con campos de varias líneas, historial de búsqueda y reemplazo, y el número de coincidencias actualizado mientras escribes
- Busca en el documento actual, en la selección o en todos los documentos abiertos
- Expresiones regulares con grupos con nombre; el reemplazo admite `$1`, `${name}`, y `\U` `\L` `\E` y `\u` `\l` para cambiar mayúsculas; un menú Insertar regex y una referencia de sintaxis integrada en tu idioma
- Buscar todo (⌥⌘G) lista cada coincidencia agrupada por documento; haz clic o usa ↑↓ para saltar, y ⌘↩ reemplaza solo el resultado seleccionado; Seleccionar todas las coincidencias las convierte en múltiples cursores
- Reemplazo múltiple (⌥⇧⌘F) aplica una lista ordenada de reglas en un solo paso de deshacer, muestra las coincidencias de cada regla y marca los patrones no válidos; guarda conjuntos de reglas con nombre, impórtalos y expórtalos

### Herramientas de texto

- Líneas: ordenar (también por patrón o longitud), eliminar o contar duplicadas, invertir, mezclar, filtrar, cambiar mayúsculas y minúsculas, numerar, añadir un prefijo o sufijo
- Texto › Transformar: ancho completo ↔ medio ancho, normalización Unicode (NFC, NFD, NFKC, NFKD, NFKC Casefold), codificar / decodificar URL y Base64, entidades HTML y escapes de cadenas JSON, formatear o minimizar JSON y XML, sangría con espacios o tabulaciones, unir líneas en blanco
- Envolver la selección entre comillas, paréntesis o cualquier par personalizado
- Recuento opcional en la barra de estado: caracteres, palabras, líneas o bytes, de la selección si la hay

### Archivos y sesiones

- Detecta codificaciones y finales de línea (UTF-8, UTF-16, GB18030, Big5, Shift_JIS, EUC-KR…) y los convierte desde la barra de estado
- Sigue `.editorconfig`: sangría, finales de línea, codificación de los archivos nuevos, espacios al final de línea y salto de línea final, archivo por archivo; la barra de estado muestra de qué archivo vienen las reglas
- Los archivos grandes siguen fluidos: índice de líneas incremental, análisis léxico en segundo plano, resaltado solo de lo visible
- ⌘Q sale sin pedir que guardes; el siguiente inicio restaura cada ventana, pestaña, posición del cursor y del desplazamiento, la barra lateral, los documentos sin título y los cambios sin guardar
- **Archivo › Historial de versiones…** compara el documento con versiones anteriores que guarda macOS y restaura una en un solo paso que se puede deshacer; tras un fallo, el siguiente inicio recupera los cambios sin guardar
- Herramienta de línea de comandos `flax`: `flax .` abre una carpeta, `flax file:42` un archivo en una línea, y `git config --global core.editor "flax --wait"` convierte FlaxEditor en el editor de Git (se instala en **Ajustes › General › Herramienta de línea de comandos**)

### Aspecto y ajustes

- 20 temas incluidos (Flax Graphite, Flax Bloom, One Dark, Dracula, Monokai, Nord, Tokyo Night, Gruvbox, Catppuccin, Solarized, GitHub…), temas JSON personalizados y temas claro y oscuro por separado que siguen al sistema
- Números de línea con marcas opcionales de cambios de Git (líneas añadidas, modificadas y eliminadas desde el último commit), resaltado de la línea actual, caracteres invisibles, guías de sangría, grosor de fuente e interlineado ajustables
- Cada cambio en Ajustes se aplica al momento; reasigna cualquier comando de menú; exporta, importa o restablece todos los ajustes
- Sincronización opcional mediante iCloud Drive: los ajustes, atajos y temas, sintaxis y fragmentos personalizados llegan a tus otros Mac, y los documentos nuevos que cierras sin guardar van a **iCloud Drive › FlaxEditor › Drafts** en lugar de perderse (**Ajustes › General › iCloud Drive**)
- Interfaz en inglés, japonés, chino simplificado, chino tradicional, coreano, francés, alemán, español, italiano, portugués (Brasil) y ruso, o Según el sistema (**Ajustes › General › Idioma**)

## Rendimiento

FlaxEditor frente a CotEditor 7.2.0 en un MacBook Pro (M4 Pro, 24 GB) con macOS 27.2.1, diciembre de 2026. Cada valor es la mediana de 5 ejecuciones (3 para los archivos de 50 MB). Menos es mejor.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/benchmarks/performance-dark.svg">
  <img src="docs/benchmarks/performance-light.svg" alt="Tiempo hasta estabilizarse y memoria al abrir archivos de 1, 10 y 50 MB" width="880">
</picture>

| Prueba | App | Ventana visible (ms) | Estable (s) | Memoria (MB) |
| --- | --- | ---: | ---: | ---: |
| Abrir sin archivo | FlaxEditor | 300 | 0.35 | 44 |
|  | CotEditor | 388 | 0.63 | 49 |
| 4 KB Swift | FlaxEditor | 360 | 1.10 | 76 |
|  | CotEditor | 938 | 1.98 | 87 |
| 1 MB Swift | FlaxEditor | 376 | 1.27 | 110 |
|  | CotEditor | 952 | 1.87 | 141 |
| 10 MB Swift | FlaxEditor | 447 | 1.83 | 237 |
|  | CotEditor | 1046 | 10.12 | 633 |
| 50 MB Swift | FlaxEditor | 687 | 7.44 | 509 |
|  | CotEditor | 1390 | 141.38 | 3143 |
| 1 MB texto plano | FlaxEditor | 381 | 0.98 | 54 |
|  | CotEditor | 424 | 1.45 | 76 |
| 10 MB texto plano | FlaxEditor | 405 | 0.97 | 75 |
|  | CotEditor | 498 | 1.51 | 187 |
| 50 MB texto plano | FlaxEditor | 585 | 1.07 | 181 |
|  | CotEditor | 781 | 1.82 | 410 |

Tamaño de la app: FlaxEditor 22 MB, CotEditor 136 MB.

- **Ventana visible** es el tiempo desde la petición de apertura hasta que la ventana del documento aparece en pantalla. **Estable** llega hasta que el uso de CPU vuelve al reposo e incluye la carga, la maquetación y el resaltado de sintaxis. **Memoria** es la huella de memoria física en ese momento, como en el Monitor de Actividad.
- Cada prueba abre la app desde cero con los ajustes por omisión. Los archivos de código son las fuentes Swift de FlaxEditor repetidas hasta el tamaño indicado; el texto plano es prosa generada.
- Por encima de 3 millones de caracteres, FlaxEditor resalta solo el texto alrededor de la zona visible a medida que te desplazas, y por encima de 5 millones usa expresiones regulares en lugar de tree-sitter. CotEditor resalta el archivo entero, lo que explica la mayor parte de la diferencia en los archivos de código de 10 y 50 MB.
- Para reproducirlo, ejecuta `benchmarks/run.sh`. Mide copias de ambas apps con sus propios identificadores de paquete, así que tus ajustes y documentos abiertos no se tocan. El método está en [benchmarks/README.md](benchmarks/README.md).

## Instalación

Requiere macOS 13 o posterior, y Xcode 16 o posterior para compilar.

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

`scripts/install.sh` compila una versión Release, la instala en `/Applications` (o en `~/Applications` si no se puede escribir allí), la registra en Launch Services y la abre. Si FlaxEditor está abierto, primero se le pide que salga. Añade `--no-launch` para no abrir la app.

## Atajos de teclado

| | |
| --- | --- |
| ⇧⌘P | Paleta de comandos |
| ⌘P | Apertura rápida |
| ⌥⌘O | Abrir carpeta |
| ⌘T / ⇧⌘N | Nueva pestaña / Nueva ventana |
| ⌥⌘S | Guardar todo |
| ⇧⌘F | Buscar en la carpeta |
| ⌘F / ⌥⌘F | Buscar / Buscar y reemplazar |
| ⌘G / ⇧⌘G | Buscar siguiente / anterior |
| ⌘E / ⇧⌘E | Usar selección para buscar / reemplazar |
| ⌥⌘G / ⌥⇧⌘G | Buscar todo / Seleccionar todas las coincidencias |
| ⌥⇧⌘F | Reemplazo múltiple |
| ⌘L | Ir a la línea |
| ⌃6 | Ir al símbolo |
| ⌘D | Seleccionar siguiente aparición |
| ⌃⌘G | Seleccionar todas las apariciones |
| ⌃⇧↑ / ⌃⇧↓ | Añadir cursor arriba / abajo |
| ⇧⌘L | Dividir la selección en líneas |
| ⌘/ | Activar/desactivar comentario |
| ⌘] / ⌘[ | Aumentar / Reducir sangría |
| ⌥⌘↑ / ⌥⌘↓ | Mover líneas arriba / abajo |
| ⇧⌘D / ⇧⌘K | Duplicar / eliminar líneas |
| ⌃⌘J | Unir líneas |
| ⌃⇧⌘→ / ⌃⇧⌘← | Ampliar / Reducir selección |
| ⌃Q | Reajustar párrafo |
| ⌃M | Saltar al paréntesis correspondiente |
| ⌥⌘← / ⌥⌘→ | Contraer / Expandir |
| ⌥⌘\| | Filtrar con un comando de shell |
| ⌥Esc | Completar palabra |
| ⌘} / ⌘{ | Pestaña siguiente / anterior |
| ⌘1 … ⌘9 | Ir a la pestaña n (⌘9: la última) |
| ⌃Tab | Cambiar a la pestaña usada recientemente |
| ⇧⌘T | Reabrir pestaña cerrada |
| ⌃⌘S | Mostrar / ocultar barra lateral |
| ⇧⌘V | Previsualización de Markdown: editor → lado a lado → previsualización |
| ⌘+ / ⌘- / ⌘0 | Ampliar / Reducir / Tamaño real |

Cualquier atajo se puede cambiar en **Ajustes › Atajos**.

## Novedades

- **1.7.0** Una ventana Buscar y reemplazar que busca en todos los documentos abiertos, con grupos con nombre y cambio de mayúsculas en el reemplazo, historial y una referencia de expresiones regulares integrada; suelta una carpeta sobre una ventana del editor para abrirla como proyecto
- **1.6.0** Resaltado de sintaxis incremental mientras escribes, búsqueda en segundo plano y recarga automática de los archivos que cambian otras apps
- **1.5.0** Editor dividido, comparación lado a lado, historial de versiones, sincronización con iCloud Drive, desplazamiento fijo, Mermaid y fórmulas en la previsualización de Markdown
- **1.4.0** Siete idiomas más para la interfaz: coreano, francés, alemán, español, italiano, portugués (Brasil) y ruso
- **1.3.0** Barra de herramientas de la previsualización para fuentes y zoom; la exportación a PDF la sigue
- **1.2.0** Exportar Markdown como PDF con marcadores de encabezados, números de página y fuentes personalizadas
- **1.1.0** Previsualización de Markdown con vista dividida, desplazamiento sincronizado y resaltado de código acorde al tema
- **1.0.2** Fuera de las ventanas de proyecto, la apertura rápida con ⌘P busca entre las pestañas abiertas
- **1.0.1** Atajos estándar de macOS: Nueva pestaña, Nueva ventana, Guardar todo, Imprimir, movimiento por subpalabras y más
- **1.0.0** Primera versión estable

## Compilar desde el código fuente

```sh
# Compilar
xcodebuild -project FlaxEditor.xcodeproj -scheme FlaxEditor -configuration Debug SYMROOT="$PWD/build" build

# Pruebas unitarias del núcleo del editor (sin compilar con Xcode)
cd Packages/EditorCore && swift test

# Comprobar que cada texto de la interfaz está traducido a cada idioma admitido
scripts/check-localizations.py
```

El proyecto usa grupos sincronizados con carpetas, así que los archivos fuente nuevos no requieren cambios en el proyecto. Los textos de la interfaz están en el String Catalog `FlaxEditor/Localizable.xcstrings` (idioma de desarrollo: inglés).

| Ruta | Contenido |
| --- | --- |
| `FlaxEditor/App` | Delegado de la app, menú principal, paleta de comandos (solo código, sin storyboards) |
| `FlaxEditor/Document` | NSDocument y ventanas de un solo archivo |
| `FlaxEditor/Editor` | Vista de texto, margen y plegado, barra de estado, resaltado, previsualización de Markdown y exportación a PDF |
| `FlaxEditor/Find` | Ventana Buscar y reemplazar, resultados de Buscar todo, referencia de expresiones regulares, panel de reemplazo múltiple |
| `FlaxEditor/Project` | Ventana de proyecto: árbol de archivos, pestañas, apertura rápida, búsqueda en la carpeta |
| `FlaxEditor/Settings` | Ventana y paneles de Ajustes |
| `Packages/EditorCore` | Paquete Swift independiente de la interfaz, con pruebas unitarias: definiciones de sintaxis y consultas de tree-sitter, temas, operaciones de líneas, varios cursores, fragmentos, autocompletado, reemplazo múltiple, transformaciones de texto, Markdown a HTML |
| `design/` | Imagen original del icono y su generador |

## Licencia

FlaxEditor se publica con la [licencia MIT](LICENSE). Los temas incluidos están adaptados de otros proyectos; tree-sitter, SwiftTreeSitter, las gramáticas de los lenguajes, swift-markdown y cmark-gfm se usan bajo sus licencias MIT, BSD y Apache 2.0; consulta [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
