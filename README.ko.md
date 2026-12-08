<p align="center">
  <img src="design/AppIcon-1024.png" width="128" alt="FlaxEditor 아이콘">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">AppKit으로 만든 가볍고 네이티브한 macOS용 텍스트 편집기.</p>

<p align="center">
  <a href="README.md">English</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.zh-TW.md">繁體中文</a> · <b>한국어</b> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.es.md">Español</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.ru.md">Русский</a>
</p>

![파일 트리, 탭, Markdown 미리보기를 보여주는 프로젝트 윈도우](docs/screenshots/markdown-preview.png)

FlaxEditor는 코드와 일반 텍스트를 위한 작고 빠른 편집기입니다. 파일 하나나 폴더 전체를 열 수 있고, 36개 언어의 구문을 강조하며(그중 15개는 tree-sitter 사용), Markdown을 미리 보고 PDF로 내보낼 수 있습니다. 모든 명령은 키 한 번으로 실행됩니다. Electron도, 플러그인도, 백그라운드 서비스도 없습니다.

## 주요 특징

- **네이티브하고 가볍습니다.** 순수 AppKit과 TextKit으로 만들어져 아주 큰 파일에서도 매끄럽게 동작합니다.
- **tree-sitter 구문 강조**: 15개 언어를 지원하며 편집할 때마다 증분 파싱합니다.
- **다중 커서**와 열 선택, 스니펫, 단어 완성, 코드 접기.
- **Markdown 미리보기**: 편집기와 나란히 놓고 스크롤을 동기화하며 PDF로 내보낼 수 있습니다.
- **프로젝트**: 파일 트리, 탭, ⌘P 빠른 열기, 폴더에서 찾기, 개요.
- **일괄 텍스트 도구**: 다중 대치, 모두 찾기, 줄 작업과 텍스트 변형.
- **언제든 종료.** ⌘Q는 저장 여부를 묻지 않고, 다음 실행 때 모든 윈도우, 탭, 저장하지 않은 변경 사항을 복원합니다.
- **16가지 테마**, JSON 사용자 테마, 11개 언어로 된 인터페이스.

## 기능

### 편집

![단어가 나오는 모든 곳에 놓인 아홉 개의 커서](docs/screenshots/multi-cursor.png)

- 다중 커서: ⌘D로 다음 같은 항목 선택, ⌃⌘G로 같은 항목 모두 선택, ⌃⇧↑ / ⌃⇧↓로 위나 아래에 커서 추가, ⌥ 드래그로 열 선택, ⇧⌘L로 선택 영역을 줄로 분할
- 괄호 짝 표시, 괄호 자동 닫기, 언어에 맞는 스마트 들여쓰기, 코드 접기
- 선택한 단어와 같은 다른 위치를 강조
- 단어 완성: 현재 문서, 언어 키워드, 열려 있는 다른 탭, 스니펫에서 후보를 가져옵니다
- 탭 정지와 함께 편집되는 자리 표시자를 지원하는 스니펫. JSON으로 직접 추가할 수 있습니다
- 줄 이동, 복제, 삭제, 합치기, 주석 전환, 하위 단어 단위 이동
- 선택 영역을 셸 명령으로 필터(⌥⌘|)

### 구문 강조

- tree-sitter 지원 언어: Swift, Python, JavaScript, TypeScript / TSX, JSON, Go, Rust, C, C++, Bash, Markdown, HTML, CSS, YAML. 편집할 때마다 증분 파싱하고 보이는 영역만 질의하며, Markdown 코드 블록과 HTML `<script>` / `<style>` 안의 내장 언어도 색을 입힙니다
- 그 밖의 언어(Java, Kotlin, Objective-C, SQL, XML, Dockerfile, Makefile, C#, PHP, Ruby, Lua, TOML, LaTeX…), 아주 큰 파일, **설정 › 구문**에서 tree-sitter를 끈 경우에는 정규 표현식 정의를 사용합니다
- 직접 만든 JSON 구문 정의로 언어를 추가하거나 덮어쓰고 확장자를 연결할 수 있습니다

### Markdown 미리보기와 PDF 내보내기

- ⇧⌘V로 Markdown 파일을 편집기만, 편집기와 미리보기 나란히, 미리보기만 순서로 전환
- GitHub 방식 Markdown: 표, 작업 목록, 취소선, 알림, 일반 링크. 코드 블록은 편집기와 같은 tree-sitter 강조와 테마 색상을 사용합니다
- 입력하는 대로 갱신하며 바뀐 블록만 교체합니다. 편집기와 미리보기가 함께 스크롤됩니다
- 기본적으로 안전: 페이지 스크립트는 실행되지 않고 원격 이미지는 켜기 전까지 불러오지 않습니다. 로컬 이미지와 다른 `.md` 파일로의 링크는 그대로 동작합니다
- 도구 막대에서 본문과 코드 서체를 고르고 글자 크기를 확대·축소합니다
- **파일 › PDF로 내보내기…**는 용지 크기에 맞춰 페이지를 나누고 제목 책갈피, 페이지 번호, 클릭할 수 있는 링크를 넣습니다

### 프로젝트와 탭

- 폴더를 열면 디스크 변경을 따라가는 파일 트리, 현재 파일의 개요, 폴더에서 찾기(⇧⌘F, 저장하지 않은 변경 포함)를 쓸 수 있습니다
- ⌘P 빠른 열기는 퍼지 일치로 파일을 찾고, 프로젝트 윈도우 밖에서는 열린 탭을 찾습니다
- 미리보기 모드가 있는 탭, 최근 사용 순서로 전환(⌃Tab), 닫은 탭 다시 열기(⇧⌘T)
- 프로젝트마다 탭과 커서 위치를 기억합니다
- **보기 › 편집기 분할**: 오른쪽(⌘\) 또는 아래(⌥⌘\)에 두 번째 창을 열어 같은 파일이나 다른 파일을 표시하며, 탭과 파일 트리에서도 ‘분할 화면에서 열기’ 가능

### 명령 팔레트

![줄 명령과 단축키를 찾는 명령 팔레트](docs/screenshots/command-palette.png)

- ⇧⌘P는 모든 메뉴 명령과 단축키를 나열하며, 몇 글자만 입력하면 바로 실행할 수 있습니다
- 심볼로 이동(⌃6), 줄로 이동(⌘L, `줄:열`도 가능)

### 찾기와 대치

![규칙 목록과 규칙별 일치 수를 보여주는 다중 대치 패널](docs/screenshots/multiple-replace.png)

- `$1` 캡처 그룹을 쓰는 정규 표현식, 대소문자와 단어 단위 옵션, 실시간 일치 수, 선택 영역 안에서 찾기
- 모두 찾기(⌥⌘G)는 모든 일치 항목을 줄 번호와 주변 문맥과 함께 나열하고, 모든 일치 항목 선택으로 다중 커서를 만듭니다
- 다중 대치(⌥⇧⌘F)는 순서가 있는 규칙 목록을 한 번의 실행 취소 단위로 적용하고, 규칙별 일치 항목을 보여 주며 잘못된 패턴을 표시합니다. 규칙 세트는 이름을 붙여 저장하고 가져오거나 내보낼 수 있습니다

### 텍스트 도구

- 줄: 정렬(패턴이나 길이 기준도 가능), 중복 제거 또는 개수 세기, 뒤집기, 섞기, 필터, 대소문자 변경, 줄 번호, 접두사·접미사 추가
- 텍스트 › 변형: 전각 ↔ 반각, 유니코드 정규화(NFC, NFD, NFKC, NFKD, NFKC Casefold), URL과 Base64 인코딩 / 디코딩, HTML 엔티티와 JSON 문자열 이스케이프, JSON과 XML 정리 또는 압축, 들여쓰기를 공백이나 탭으로, 연속된 빈 줄 합치기
- 선택 영역을 따옴표, 괄호, 원하는 문자 쌍으로 감싸기
- 상태 막대에 글자 수 표시 가능: 문자, 단어, 줄, 바이트. 선택 영역이 있으면 그 부분을 셉니다

### 파일과 세션

- 인코딩과 줄 바꿈(UTF-8, UTF-16, GB18030, Big5, Shift_JIS, EUC-KR…)을 감지하고 상태 막대에서 변환합니다
- 큰 파일도 매끄럽게: 증분 줄 색인, 백그라운드 토큰화, 보이는 부분만 강조
- ⌘Q는 저장 확인 없이 종료하며, 다음 실행 때 모든 윈도우, 탭, 커서와 스크롤 위치, 사이드바, 제목 없는 문서, 저장하지 않은 변경 사항을 복원합니다
- **파일 › 버전 기록…** 에서 macOS가 보관한 이전 버전과 비교하고 실행 취소할 수 있는 한 단계로 복원하며, 충돌 후 다음 실행 때 저장하지 않은 편집을 되살립니다

### 모양과 설정

- 16가지 내장 테마(One Dark, Dracula, Monokai, Nord, Tokyo Night, Gruvbox, Catppuccin, Solarized, GitHub…), JSON 사용자 테마, 시스템을 따르는 라이트·다크 테마 지정
- 줄 번호, 현재 줄 강조, 보이지 않는 문자, 들여쓰기 안내선, 서체 굵기와 줄 높이 조절
- 설정의 변경은 바로 적용됩니다. 모든 메뉴 명령의 단축키를 바꿀 수 있고, 전체 설정을 내보내기·가져오기·재설정할 수 있습니다
- 선택 사항인 iCloud Drive 동기화: 설정, 단축키, 사용자 테마·구문·스니펫이 다른 Mac에도 적용되고, 저장하지 않고 닫은 새 문서는 버려지지 않고 **iCloud Drive › FlaxEditor › Drafts**에 저장됩니다(**설정 › 일반 › iCloud Drive**)
- 인터페이스: 영어, 일본어, 중국어 간체, 중국어 번체, 한국어, 프랑스어, 독일어, 스페인어, 이탈리아어, 포르투갈어(브라질), 러시아어, 또는 시스템에 맞춤(**설정 › 일반 › 언어**)

## 성능

CotEditor 7.2.0과의 비교입니다. 측정 환경은 MacBook Pro(M4 Pro, 24GB), macOS 27.2.1, 2026년 12월입니다. 각 값은 5회 측정의 중앙값입니다(50MB 파일은 3회). 값이 작을수록 좋습니다.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/benchmarks/performance-dark.svg">
  <img src="docs/benchmarks/performance-light.svg" alt="1·10·50 MB 파일을 열 때의 안정화 시간과 메모리" width="880">
</picture>

| 테스트 | 앱 | 윈도우 표시(ms) | 안정화(s) | 메모리(MB) |
| --- | --- | ---: | ---: | ---: |
| 파일 없이 실행 | FlaxEditor | 300 | 0.35 | 44 |
|  | CotEditor | 388 | 0.63 | 49 |
| 4KB Swift | FlaxEditor | 360 | 1.10 | 76 |
|  | CotEditor | 938 | 1.98 | 87 |
| 1MB Swift | FlaxEditor | 376 | 1.27 | 110 |
|  | CotEditor | 952 | 1.87 | 141 |
| 10MB Swift | FlaxEditor | 447 | 1.83 | 237 |
|  | CotEditor | 1046 | 10.12 | 633 |
| 50MB Swift | FlaxEditor | 687 | 7.44 | 509 |
|  | CotEditor | 1390 | 141.38 | 3143 |
| 1MB 일반 텍스트 | FlaxEditor | 381 | 0.98 | 54 |
|  | CotEditor | 424 | 1.45 | 76 |
| 10MB 일반 텍스트 | FlaxEditor | 405 | 0.97 | 75 |
|  | CotEditor | 498 | 1.51 | 187 |
| 50MB 일반 텍스트 | FlaxEditor | 585 | 1.07 | 181 |
|  | CotEditor | 781 | 1.82 | 410 |

앱 크기: FlaxEditor 22MB, CotEditor 136MB.

- **윈도우 표시**는 실행 요청부터 문서 윈도우가 화면에 나타날 때까지의 시간입니다. **안정화**는 CPU 사용률이 유휴 상태로 돌아올 때까지로, 불러오기, 레이아웃, 구문 강조를 포함합니다. **메모리**는 그 시점의 물리 메모리 사용량으로, 활성 상태 보기의 값과 같습니다.
- 모든 테스트는 기본 설정으로 앱을 새로 실행합니다. 코드 파일은 FlaxEditor 자체의 Swift 소스를 크기에 맞게 반복한 것이고, 일반 텍스트는 생성한 영어 문장입니다.
- 300만 자가 넘으면 FlaxEditor는 스크롤에 따라 보이는 영역 주변만 강조하고, 500만 자가 넘으면 tree-sitter 대신 정규식을 사용합니다. CotEditor는 파일 전체를 강조하므로, 10MB와 50MB 코드 파일에서의 차이는 대부분 이 때문입니다.
- 재현하려면 `benchmarks/run.sh`를 실행하세요. 두 앱의 복사본을 별도의 번들 ID로 측정하므로 설정과 열려 있는 문서에는 영향이 없습니다. 측정 방법은 [benchmarks/README.md](benchmarks/README.md)를 참고하세요.

## 설치

macOS 13 이상이 필요하며, 빌드하려면 Xcode 16 이상이 필요합니다.

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

`scripts/install.sh`는 Release 버전을 빌드해 `/Applications`(쓸 수 없으면 `~/Applications`)에 설치하고 Launch Services에 등록한 뒤 실행합니다. FlaxEditor가 실행 중이면 먼저 종료를 요청합니다. `--no-launch`를 붙이면 앱을 열지 않습니다.

## 키보드 단축키

| | |
| --- | --- |
| ⇧⌘P | 명령 팔레트 |
| ⌘P | 빠른 열기 |
| ⌥⌘O | 폴더 열기 |
| ⌘T / ⇧⌘N | 새로운 탭 / 새로운 윈도우 |
| ⌥⌘S | 모두 저장 |
| ⇧⌘F | 폴더에서 찾기 |
| ⌘F / ⌥⌘F | 찾기 / 찾기 및 대치 |
| ⌘G / ⇧⌘G | 다음 찾기 / 이전 찾기 |
| ⌘E / ⇧⌘E | 선택 항목을 찾기 / 대치에 사용 |
| ⌥⌘G / ⌥⇧⌘G | 모두 찾기 / 모든 일치 항목 선택 |
| ⌥⇧⌘F | 다중 대치 |
| ⌘L | 줄로 이동 |
| ⌃6 | 심볼로 이동 |
| ⌘D | 다음 같은 항목 선택 |
| ⌃⌘G | 같은 항목 모두 선택 |
| ⌃⇧↑ / ⌃⇧↓ | 위 / 아래에 커서 추가 |
| ⇧⌘L | 선택 영역을 줄로 분할 |
| ⌘/ | 주석 전환 |
| ⌘] / ⌘[ | 들여쓰기 / 내어쓰기 |
| ⌥⌘↑ / ⌥⌘↓ | 줄을 위 / 아래로 이동 |
| ⇧⌘D / ⇧⌘K | 줄 복제 / 줄 삭제 |
| ⌃⌘J | 줄 합치기 |
| ⌃M | 짝 괄호로 이동 |
| ⌥⌘← / ⌥⌘→ | 접기 / 펼치기 |
| ⌥⌘\| | 셸 명령으로 필터 |
| ⌥Esc | 단어 완성 |
| ⌘} / ⌘{ | 다음 탭 / 이전 탭 |
| ⌘1 … ⌘9 | n번째 탭으로 이동(⌘9: 마지막 탭) |
| ⌃Tab | 최근 사용한 탭으로 전환 |
| ⇧⌘T | 닫은 탭 다시 열기 |
| ⌃⌘S | 사이드바 보기 / 가리기 |
| ⇧⌘V | Markdown 미리보기: 편집기 → 나란히 → 미리보기 |
| ⌘+ / ⌘- / ⌘0 | 확대 / 축소 / 실제 크기 |

모든 단축키는 **설정 › 단축키**에서 바꿀 수 있습니다.

## 새로운 기능

- **1.4.0** 인터페이스 언어 7개 추가: 한국어, 프랑스어, 독일어, 스페인어, 이탈리아어, 포르투갈어(브라질), 러시아어
- **1.3.0** 미리보기 도구 막대에서 서체와 확대·축소 설정. PDF 내보내기도 이를 따릅니다
- **1.2.0** Markdown을 PDF로 내보내기: 제목 책갈피, 페이지 번호, 서체 지정
- **1.1.0** Markdown 미리보기: 나란히 보기, 스크롤 동기화, 테마에 맞춘 코드 강조
- **1.0.2** 프로젝트 윈도우 밖에서는 ⌘P 빠른 열기가 열린 탭을 검색
- **1.0.1** macOS 표준 단축키: 새로운 탭, 새로운 윈도우, 모두 저장, 프린트, 하위 단어 이동 등
- **1.0.0** 첫 안정 버전

### 로드맵

- [ ] 편집기 분할

## 소스에서 빌드

```sh
# 빌드
xcodebuild -project FlaxEditor.xcodeproj -scheme FlaxEditor -configuration Debug SYMROOT="$PWD/build" build

# 편집기 코어의 단위 테스트(Xcode 빌드 불필요)
cd Packages/EditorCore && swift test

# 모든 인터페이스 문자열이 지원하는 모든 언어로 번역되었는지 확인
scripts/check-localizations.py
```

프로젝트는 폴더와 동기화되는 그룹을 사용하므로 소스 파일을 추가해도 프로젝트를 수정할 필요가 없습니다. 인터페이스 문자열은 String Catalog `FlaxEditor/Localizable.xcstrings`에 있습니다(개발 언어: 영어).

| 경로 | 내용 |
| --- | --- |
| `FlaxEditor/App` | 앱 델리게이트, 메인 메뉴, 명령 팔레트(코드만 사용, storyboard 없음) |
| `FlaxEditor/Document` | NSDocument와 단일 파일 윈도우 |
| `FlaxEditor/Editor` | 텍스트 뷰, 줄 번호와 접기, 상태 막대, 구문 강조, Markdown 미리보기와 PDF 내보내기 |
| `FlaxEditor/Find` | 찾기 막대, 모두 찾기 결과, 다중 대치 패널 |
| `FlaxEditor/Project` | 프로젝트 윈도우: 파일 트리, 탭, 빠른 열기, 폴더 검색 |
| `FlaxEditor/Settings` | 설정 윈도우와 각 패널 |
| `Packages/EditorCore` | UI와 무관한 Swift 패키지와 단위 테스트: 구문 정의와 tree-sitter 질의, 테마, 줄 작업, 다중 커서, 스니펫, 완성, 다중 대치, 텍스트 변형, Markdown을 HTML로 변환 |
| `design/` | 앱 아이콘 원본 이미지와 생성 스크립트 |

## 라이선스

FlaxEditor는 [MIT 라이선스](LICENSE)로 배포됩니다. 내장 테마는 다른 프로젝트에서 가져와 수정했으며, tree-sitter, SwiftTreeSitter, 각 언어 문법, swift-markdown, cmark-gfm은 각각 MIT, BSD, Apache 2.0 라이선스에 따라 사용합니다. 자세한 내용은 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)를 참고하세요.
