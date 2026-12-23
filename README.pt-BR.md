<p align="center">
  <img src="design/AppIcon-1024.png" width="128" alt="Ícone do FlaxEditor">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">Um editor de texto leve e nativo para macOS, feito com AppKit.</p>

<p align="center">
  <a href="README.md">English</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.zh-TW.md">繁體中文</a> · <a href="README.ko.md">한국어</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.es.md">Español</a> · <a href="README.it.md">Italiano</a> · <b>Português (Brasil)</b> · <a href="README.ru.md">Русский</a>
</p>

![Janela de projeto com o tema Tokyo Night: árvore de arquivos, abas e destaque tree-sitter de um arquivo Swift](docs/screenshots/project.png)

O FlaxEditor é um editor pequeno e rápido para código e texto simples. Ele abre arquivos avulsos ou pastas inteiras, destaca 39 linguagens (16 delas com tree-sitter), pré-visualiza Markdown e o exporta como PDF, e deixa cada comando a um atalho de distância. Sem Electron, sem plugins, sem serviços em segundo plano.

## Destaques

- **Nativo e leve.** Apenas AppKit e TextKit, e responsivo mesmo com arquivos muito grandes.
- **Destaque com tree-sitter** para 15 linguagens, com análise incremental a cada edição.
- **Vários cursores** e seleção em coluna, snippets, completar palavras, recolhimento de código.
- **Pré-visualização do Markdown** ao lado do editor, com rolagem sincronizada e exportação para PDF.
- **Projetos**: árvore de arquivos, abas, Abertura Rápida com ⌘P, busca na pasta, estrutura.
- **Janela Buscar e substituir**: expressões regulares com grupos nomeados e conversão de maiúsculas, em todos os documentos abertos, com os resultados agrupados por arquivo.
- **Ferramentas de texto em lote**: Substituição Múltipla, operações de linhas e transformações de texto.
- **Saia quando quiser.** O ⌘Q nunca pede para salvar; a próxima abertura restaura todas as janelas, abas e alterações não salvas.
- **20 temas**, temas JSON personalizados e uma interface em 11 idiomas.

## Recursos

### Edição

![Cinco cursores, um em cada ocorrência de uma palavra](docs/screenshots/multi-cursor.png)

- Vários cursores: ⌘D seleciona a próxima ocorrência, ⌃⌘G todas as ocorrências, ⌃⇧↑ / ⌃⇧↓ adicionam um cursor acima ou abaixo, ⌥ e arrastar faz uma seleção em coluna, ⇧⌘L divide a seleção em linhas
- Correspondência de parênteses, fechamento automático de pares, indentação inteligente conforme a linguagem e recolhimento de código
- Expandir / reduzir a seleção pela sintaxe (⌃⇧⌘→ / ⌃⇧⌘←): palavra, string, parênteses, instrução, função, em cada cursor
- Digitar aspas ou parênteses envolve a seleção; no Markdown também * _ ~
- A rolagem fixa mantém no topo a função, o tipo ou o título atual; um clique leva até lá
- Reajustar parágrafo (⌃Q) a uma largura fixa, mantendo marcas de comentário, citações e recuo de listas
- Retorno continua listas Markdown: marcadores, números (renumerando os seguintes) e caixas de tarefas; em um item vazio, encerra a lista
- Destaca as outras ocorrências da palavra selecionada
- Completar palavras a partir do documento, das palavras-chave da linguagem, de outras abas abertas e dos snippets
- Snippets com paradas de tabulação e espaços reservados espelhados; adicione os seus em JSON
- Mover, duplicar, apagar e unir linhas, ativar ou desativar comentários, mover por subpalavras
- Filtrar a seleção por qualquer comando de shell (⌥⌘|)
- Formatar com seu próprio comando para cada linguagem (como `prettier --stdin-filepath {file}`), ao salvar com ⌘S ou com **Texto › Formatar Agora**: só as linhas que mudam são substituídas, então cursores e dobras ficam no lugar (**Ajustes › Arquivos**)

### Destaque de sintaxe

- tree-sitter para Swift, Python, JavaScript, TypeScript / TSX, JSON, Go, Rust, C, C++, Bash, Markdown, HTML, CSS e YAML: análise incremental a cada edição, só a área visível é consultada, e linguagens embutidas são coloridas em blocos de código Markdown e em `<script>` / `<style>` do HTML; a estrutura e o dobramento de código também seguem a árvore sintática
- Definições com expressões regulares para as demais linguagens (Java, Kotlin, Objective-C, SQL, XML, Dockerfile, Makefile, C#, PHP, Ruby, Lua, TOML, LaTeX…), para arquivos muito grandes e quando o tree-sitter está desativado em **Ajustes › Sintaxe**
- Adicione ou substitua linguagens com suas próprias definições JSON e associe extensões a elas

### Pré-visualização do Markdown e exportação para PDF

![Um README ao lado da pré-visualização ao vivo, com uma tabela, um diagrama Mermaid, fórmulas e uma lista de tarefas](docs/screenshots/markdown-preview.png)

- ⇧⌘V alterna um arquivo Markdown entre só o editor, editor e pré-visualização lado a lado, e só a pré-visualização
- Markdown no estilo do GitHub: tabelas, listas de tarefas, tachado, alertas e links simples; os blocos de código usam o destaque tree-sitter e as cores do tema do editor
- Atualiza enquanto você digita, substituindo só os blocos alterados; o editor e a pré-visualização rolam juntos
- Seguro por padrão: nenhum script na página, e imagens remotas ficam desligadas até você ativá-las; imagens locais e links para outros arquivos `.md` funcionam
- Uma barra de ferramentas escolhe as fontes do texto e do código e amplia o texto
- **Arquivo › Exportar como PDF…** pagina conforme o tamanho do papel, com marcadores para os títulos, números de página e links clicáveis
- Cole ou arraste uma imagem para um arquivo Markdown: ela é salva em uma pasta `assets` ao lado do documento e vinculada com um caminho relativo

### Projetos e abas

- Abra uma pasta para ter uma árvore de arquivos que acompanha as mudanças no disco, a estrutura do arquivo atual e a busca na pasta (⇧⌘F), incluindo alterações não salvas
- Solte uma pasta sobre uma janela do editor para abri-la como projeto
- Crie, renomeie e mova para o Lixo arquivos e pastas direto na árvore de arquivos; as abas abertas acompanham a mudança de nome
- A Abertura Rápida com ⌘P encontra arquivos por correspondência aproximada; fora de uma janela de projeto, ela busca entre as abas abertas
- Abas com modo de pré-visualização, troca para a aba usada recentemente (⌃Tab) e reabertura de abas fechadas (⇧⌘T)
- Cada projeto lembra suas abas e posições do cursor
- **Visualizar › Dividir Editor**: um segundo painel à direita (⌘\) ou abaixo (⌥⌘\), com o mesmo arquivo ou outro; as abas e a árvore de arquivos oferecem Abrir na Divisão

### Paleta de comandos

- ⇧⌘P lista todos os comandos dos menus com seus atalhos; digite algumas letras para executar qualquer um
- Ir para o Símbolo (⌃6) e Ir para a Linha (⌘L, também `linha:coluna`)

### Buscar e substituir

![Janela Buscar e substituir buscando em todos os documentos abertos, com os resultados de Buscar Tudo agrupados por arquivo](docs/screenshots/find-replace.png)

- Uma janela flutuante Buscar e substituir (⌘F, ⌥⌘F) com campos de várias linhas, histórico de busca e substituição e o número de ocorrências atualizado enquanto você digita
- Busque no documento atual, na seleção ou em todos os documentos abertos
- Expressões regulares com grupos nomeados; a substituição aceita `$1`, `${name}`, e `\U` `\L` `\E` e `\u` `\l` para mudar maiúsculas e minúsculas; um menu Inserir regex e uma referência de sintaxe embutida no seu idioma
- Buscar Tudo (⌥⌘G) lista cada ocorrência agrupada por documento; clique ou use ↑↓ para ir até ela, e ⌘↩ substitui só o resultado selecionado; Selecionar Todas as Ocorrências as transforma em vários cursores
- Substituição Múltipla (⌥⇧⌘F) aplica uma lista ordenada de regras em um único passo de desfazer, mostra as ocorrências de cada regra e marca padrões inválidos; salve conjuntos de regras com nome, importe e exporte

### Ferramentas de texto

- Linhas: ordenar (também por padrão ou comprimento), remover ou contar duplicadas, inverter, embaralhar, filtrar, mudar maiúsculas e minúsculas, numerar, adicionar prefixo ou sufixo
- Texto › Transformar: largura total ↔ meia largura, normalização Unicode (NFC, NFD, NFKC, NFKD, NFKC Casefold), codificar / decodificar URL e Base64, entidades HTML e escapes de strings JSON, formatar ou minificar JSON e XML, indentação com espaços ou tabulações, juntar linhas em branco
- Envolver a seleção com aspas, parênteses ou qualquer par personalizado
- Contagem opcional na barra de status: caracteres, palavras, linhas ou bytes, da seleção quando houver

### Arquivos e sessões

- Detecta codificações e finais de linha (UTF-8, UTF-16, GB18030, Big5, Shift_JIS, EUC-KR…) e os converte pela barra de status
- Segue o `.editorconfig`: indentação, quebras de linha, codificação de arquivos novos, espaços no fim da linha e quebra de linha final, arquivo por arquivo; a barra de status mostra de qual arquivo vêm as regras
- Arquivos grandes continuam ágeis: índice de linhas incremental, análise léxica em segundo plano, destaque só do que está visível
- O ⌘Q sai sem pedir para salvar; a próxima abertura restaura todas as janelas, abas, posições do cursor e da rolagem, a barra lateral, documentos sem título e alterações não salvas
- **Arquivo › Histórico de Versões…** compara o documento com versões anteriores guardadas pelo macOS e restaura uma em um único passo que pode ser desfeito; após uma falha, a próxima abertura recupera as alterações não salvas
- Ferramenta de linha de comando `flax`: `flax .` abre uma pasta, `flax file:42` um arquivo em uma linha, e `git config --global core.editor "flax --wait"` faz do FlaxEditor o editor do Git (instale em **Ajustes › Geral › Ferramenta de Linha de Comando**)

### Aparência e ajustes

- 20 temas incluídos (Flax Graphite, Flax Bloom, One Dark, Dracula, Monokai, Nord, Tokyo Night, Gruvbox, Catppuccin, Solarized, GitHub…), temas JSON personalizados e temas claro e escuro separados que seguem o sistema
- Números de linha com marcadores opcionais de alterações do Git (linhas adicionadas, modificadas e excluídas desde o último commit), destaque da linha atual, caracteres invisíveis, guias de indentação, peso da fonte e altura da linha ajustáveis
- Cada mudança nos Ajustes vale na hora; reatribua qualquer comando de menu; exporte, importe ou redefina todos os ajustes
- Sincronização opcional pelo iCloud Drive: ajustes, atalhos e temas, sintaxes e snippets personalizados vão junto para seus outros Macs, e documentos novos fechados sem salvar vão para **iCloud Drive › FlaxEditor › Drafts** em vez de se perderem (**Ajustes › Geral › iCloud Drive**)
- Interface em inglês, japonês, chinês simplificado, chinês tradicional, coreano, francês, alemão, espanhol, italiano, português (Brasil) e russo, ou Igual ao Sistema (**Ajustes › Geral › Idioma**)

## Desempenho

FlaxEditor comparado ao CotEditor 7.2.0 em um MacBook Pro (M4 Pro, 24 GB) com macOS 27.2.1, dezembro de 2026. Cada valor é a mediana de 5 execuções (3 para os arquivos de 50 MB). Menor é melhor.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/benchmarks/performance-dark.svg">
  <img src="docs/benchmarks/performance-light.svg" alt="Tempo até estabilizar e memória ao abrir arquivos de 1, 10 e 50 MB" width="880">
</picture>

| Teste | App | Janela visível (ms) | Estabilizado (s) | Memória (MB) |
| --- | --- | ---: | ---: | ---: |
| Abrir sem arquivo | FlaxEditor | 300 | 0.35 | 44 |
|  | CotEditor | 388 | 0.63 | 49 |
| 4 KB Swift | FlaxEditor | 360 | 1.10 | 76 |
|  | CotEditor | 938 | 1.98 | 87 |
| 1 MB Swift | FlaxEditor | 376 | 1.27 | 110 |
|  | CotEditor | 952 | 1.87 | 141 |
| 10 MB Swift | FlaxEditor | 447 | 1.83 | 237 |
|  | CotEditor | 1046 | 10.12 | 633 |
| 50 MB Swift | FlaxEditor | 687 | 7.44 | 509 |
|  | CotEditor | 1390 | 141.38 | 3143 |
| 1 MB texto simples | FlaxEditor | 381 | 0.98 | 54 |
|  | CotEditor | 424 | 1.45 | 76 |
| 10 MB texto simples | FlaxEditor | 405 | 0.97 | 75 |
|  | CotEditor | 498 | 1.51 | 187 |
| 50 MB texto simples | FlaxEditor | 585 | 1.07 | 181 |
|  | CotEditor | 781 | 1.82 | 410 |

Tamanho do app: FlaxEditor 22 MB, CotEditor 136 MB.

- **Janela visível** é o tempo entre o pedido de abertura e a janela do documento aparecer na tela. **Estabilizado** vai até o uso de CPU voltar ao repouso e inclui carregamento, layout e realce de sintaxe. **Memória** é o consumo de memória física nesse momento, como no Monitor de Atividade.
- Cada teste abre o app do zero com os ajustes padrão. Os arquivos de código são as fontes Swift do próprio FlaxEditor repetidas até o tamanho indicado; o texto simples é prosa gerada.
- Acima de 3 milhões de caracteres, o FlaxEditor realça só o texto em volta da área visível conforme você rola, e acima de 5 milhões usa expressões regulares em vez de tree-sitter. O CotEditor realça o arquivo inteiro, o que explica a maior parte da diferença nos arquivos de código de 10 e 50 MB.
- Para reproduzir, execute `benchmarks/run.sh`. O script mede cópias dos dois apps com identificadores de pacote próprios, então seus ajustes e documentos abertos não são afetados. O método está em [benchmarks/README.md](benchmarks/README.md).

## Instalação

Requer macOS 13 ou posterior, e Xcode 16 ou posterior para compilar.

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

O `scripts/install.sh` compila uma versão Release, instala em `/Applications` (ou em `~/Applications` se não for possível gravar lá), registra no Launch Services e abre o app. Se o FlaxEditor estiver aberto, ele é solicitado a encerrar antes. Use `--no-launch` para não abrir o app.

## Atalhos de teclado

| | |
| --- | --- |
| ⇧⌘P | Paleta de comandos |
| ⌘P | Abertura Rápida |
| ⌥⌘O | Abrir Pasta |
| ⌘T / ⇧⌘N | Nova Aba / Nova Janela |
| ⌥⌘S | Salvar Tudo |
| ⇧⌘F | Buscar na Pasta |
| ⌘F / ⌥⌘F | Buscar / Buscar e Substituir |
| ⌘G / ⇧⌘G | Buscar Próximo / Anterior |
| ⌘E / ⇧⌘E | Usar Seleção para Buscar / Substituir |
| ⌥⌘G / ⌥⇧⌘G | Buscar Tudo / Selecionar Todas as Correspondências |
| ⌥⇧⌘F | Substituição Múltipla |
| ⌘L | Ir para a Linha |
| ⌃6 | Ir para o Símbolo |
| ⌘D | Selecionar Próxima Ocorrência |
| ⌃⌘G | Selecionar Todas as Ocorrências |
| ⌃⇧↑ / ⌃⇧↓ | Adicionar Cursor Acima / Abaixo |
| ⇧⌘L | Dividir Seleção em Linhas |
| ⌘/ | Ativar/Desativar Comentário |
| ⌘] / ⌘[ | Indentar / Desindentar |
| ⌥⌘↑ / ⌥⌘↓ | Mover Linhas para Cima / Baixo |
| ⇧⌘D / ⇧⌘K | Duplicar / Apagar Linhas |
| ⌃⌘J | Unir Linhas |
| ⌃⇧⌘→ / ⌃⇧⌘← | Expandir / Reduzir Seleção |
| ⌃Q | Reajustar Parágrafo |
| ⌃M | Ir para o Parêntese Correspondente |
| ⌥⌘← / ⌥⌘→ | Recolher / Expandir |
| ⌥⌘\| | Filtrar com Comando Shell |
| ⌥Esc | Completar Palavra |
| ⌘} / ⌘{ | Próxima Aba / Aba Anterior |
| ⌘1 … ⌘9 | Ir para a aba n (⌘9: a última) |
| ⌃Tab | Trocar para a Aba Usada Recentemente |
| ⇧⌘T | Reabrir Aba Fechada |
| ⌃⌘S | Mostrar / Ocultar Barra Lateral |
| ⇧⌘V | Pré-visualização do Markdown: editor → lado a lado → pré-visualização |
| ⌘+ / ⌘- / ⌘0 | Ampliar / Reduzir / Tamanho Real |

Qualquer atalho pode ser alterado em **Ajustes › Atalhos**.

## Novidades

- **1.7.0** Uma janela Buscar e substituir que busca em todos os documentos abertos, com grupos nomeados e conversão de maiúsculas na substituição, histórico e uma referência de expressões regulares embutida; solte uma pasta sobre uma janela do editor para abri-la como projeto
- **1.6.0** Destaque de sintaxe incremental enquanto você digita, busca em segundo plano e recarga automática de arquivos alterados por outros apps
- **1.5.0** Editor dividido, comparação lado a lado, histórico de versões, sincronização pelo iCloud Drive, rolagem fixa, Mermaid e fórmulas na pré-visualização do Markdown
- **1.4.0** Mais sete idiomas na interface: coreano, francês, alemão, espanhol, italiano, português (Brasil) e russo
- **1.3.0** Barra de ferramentas da pré-visualização para fontes e zoom; a exportação para PDF segue esses ajustes
- **1.2.0** Exportar Markdown como PDF com marcadores dos títulos, números de página e fontes personalizadas
- **1.1.0** Pré-visualização do Markdown com visualização dividida, rolagem sincronizada e destaque de código no tema do editor
- **1.0.2** Fora das janelas de projeto, a Abertura Rápida com ⌘P busca entre as abas abertas
- **1.0.1** Atalhos padrão do macOS: Nova Aba, Nova Janela, Salvar Tudo, Imprimir, movimento por subpalavras e mais
- **1.0.0** Primeira versão estável

## Compilar a partir do código-fonte

```sh
# Compilar
xcodebuild -project FlaxEditor.xcodeproj -scheme FlaxEditor -configuration Debug SYMROOT="$PWD/build" build

# Testes de unidade do núcleo do editor (sem compilar no Xcode)
cd Packages/EditorCore && swift test

# Verificar se cada texto da interface está traduzido para cada idioma suportado
scripts/check-localizations.py
```

O projeto usa grupos sincronizados com pastas, então novos arquivos-fonte não exigem mudanças no projeto. Os textos da interface ficam no String Catalog `FlaxEditor/Localizable.xcstrings` (idioma de desenvolvimento: inglês).

| Caminho | Conteúdo |
| --- | --- |
| `FlaxEditor/App` | Delegate do app, menu principal, paleta de comandos (só código, sem storyboards) |
| `FlaxEditor/Document` | NSDocument e janelas de arquivo único |
| `FlaxEditor/Editor` | Visualização de texto, margem e recolhimento, barra de status, destaque, pré-visualização do Markdown e exportação para PDF |
| `FlaxEditor/Find` | Janela Buscar e substituir, resultados de Buscar Tudo, referência de expressões regulares, painel de Substituição Múltipla |
| `FlaxEditor/Project` | Janela de projeto: árvore de arquivos, abas, Abertura Rápida, busca na pasta |
| `FlaxEditor/Settings` | Janela e painéis de Ajustes |
| `Packages/EditorCore` | Pacote Swift independente da interface, com testes de unidade: definições de sintaxe e consultas do tree-sitter, temas, operações de linhas, vários cursores, snippets, completar palavras, Substituição Múltipla, transformações de texto, Markdown para HTML |
| `design/` | Imagem original do ícone e seu gerador |

## Licença

O FlaxEditor é distribuído sob a [Licença MIT](LICENSE). Os temas incluídos foram adaptados de outros projetos; tree-sitter, SwiftTreeSitter, as gramáticas das linguagens, swift-markdown e cmark-gfm são usados sob suas licenças MIT, BSD e Apache 2.0; veja [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
