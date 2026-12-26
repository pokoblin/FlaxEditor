<p align="center">
  <img src="design/AppIcon-1024.png" width="144" alt="FlaxEditor">
</p>

<h1 align="center">FlaxEditor</h1>

<p align="center">
  작고 빠른 macOS용 네이티브 텍스트 편집기.<br>
  메모, Markdown, 일반 텍스트를 위해 만들었으며, 모든 명령을 키보드로 바로 실행합니다.
</p>

<p align="center">
  <a href="https://github.com/pokoblin/FlaxEditor/releases/latest"><b>다운로드</b></a>
  &nbsp;·&nbsp; <a href="#기능">기능</a>
  &nbsp;·&nbsp; <a href="#키보드-단축키">키보드 단축키</a>
  &nbsp;·&nbsp; <a href="#소스에서-빌드">빌드</a>
</p>

<p align="center">
  <sub><a href="README.md">English</a> · <a href="README.ja.md">日本語</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.zh-TW.md">繁體中文</a> · <b>한국어</b> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.es.md">Español</a> · <a href="README.it.md">Italiano</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.ru.md">Русский</a></sub>
</p>

<p align="center">
  <img src="docs/screenshots/bloom-dark.png" width="980" alt="Flax Bloom Dark 테마에서 Markdown 여행 메모와 실시간 미리보기를 나란히 표시한 화면">
</p>

<h3 align="center">Markdown을 쓰면 페이지가 보입니다</h3>

<p align="center">
  입력하는 대로 미리보기가 바뀌고 스크롤도 함께 움직입니다.<br>
  표, 작업 목록, Mermaid 다이어그램, 수식을 지원하며 PDF로 내보낼 수 있습니다.
</p>

<p align="center">
  <img src="docs/screenshots/bloom-light.png" width="980" alt="Flax Bloom Light 테마의 일반 텍스트 일정표에서 “to confirm” 다섯 곳에 커서를 하나씩 둔 화면">
</p>

<h3 align="center">모든 곳을 한 번에 바꾸기</h3>

<p align="center">
  같은 항목마다 커서를 두거나 드래그로 열을 선택하고, 한 번만 입력하세요.<br>
  정렬, 정리, 변환은 ‘텍스트’ 메뉴에서 한꺼번에 할 수 있습니다.
</p>

## 기능

<table>
  <tr>
    <td width="50%" valign="top">
      <b>편집</b><br>
      다중 커서, 열 선택, 스니펫, 단어 완성, 코드 접기, 지정한 너비로 단락 다시 맞춤.
    </td>
    <td width="50%" valign="top">
      <b>찾기 및 대치</b><br>
      이름 있는 그룹과 대소문자 변환을 지원하는 정규 표현식으로 문서, 열린 모든 파일 또는 폴더 전체를 검색합니다.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>텍스트 도구</b><br>
      줄 정렬, 필터, 번호 매기기, 중복 제거. 유니코드 정규화, URL, Base64, HTML 엔티티, JSON, XML 변환.
    </td>
    <td valign="top">
      <b>폴더와 탭</b><br>
      파일 트리, 빠른 열기, 개요, 편집기 분할. Git 변경 표시도 켤 수 있습니다.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>언제든 종료</b><br>
      ⌘Q를 눌러도 저장할지 묻지 않습니다. 다음에 실행하면 윈도우, 탭, 저장하지 않은 변경 사항이 모두 돌아옵니다.
    </td>
    <td valign="top">
      <b>어떤 파일이든</b><br>
      39개 언어 강조, 동아시아 인코딩 감지, <code>.editorconfig</code> 지원. 큰 파일에서도 빠르게 반응합니다.
    </td>
  </tr>
  <tr>
    <td valign="top">
      <b>나만의 모양</b><br>
      Flax Bloom이 시스템의 라이트 / 다크 모드를 따릅니다. 20개 테마 중에서 고르거나 JSON으로 직접 만들 수 있습니다.
    </td>
    <td valign="top">
      <b>Mac다운 앱</b><br>
      순수 AppKit, 11개 인터페이스 언어, 선택적 iCloud Drive 동기화, 터미널용 <code>flax</code> 명령.
    </td>
  </tr>
</table>

## 설치

[최신 릴리스](https://github.com/pokoblin/FlaxEditor/releases/latest)에서 DMG를 다운로드해 FlaxEditor를 응용 프로그램 폴더로 드래그하세요. macOS 13 이상이 필요하며 Apple Silicon과 Intel을 모두 지원합니다.

## 키보드 단축키

<table>
  <tr>
    <td width="15%" align="right">⇧⌘P</td>
    <td width="35%">명령 팔레트</td>
    <td width="15%" align="right">⌘D</td>
    <td width="35%">다음 같은 항목 선택</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘P</td>
    <td width="35%">빠른 열기</td>
    <td width="15%" align="right">⌃⌘G</td>
    <td width="35%">같은 항목 모두 선택</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌘F</td>
    <td width="35%">찾기</td>
    <td width="15%" align="right">⌥ 드래그</td>
    <td width="35%">열 선택</td>
  </tr>
  <tr>
    <td width="15%" align="right">⌥⌘F</td>
    <td width="35%">찾기 및 대치</td>
    <td width="15%" align="right">⌥⌘↑ / ⌥⌘↓</td>
    <td width="35%">줄을 위 / 아래로 이동</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘F</td>
    <td width="35%">폴더에서 찾기</td>
    <td width="15%" align="right">⌃Q</td>
    <td width="35%">단락 다시 맞춤</td>
  </tr>
  <tr>
    <td width="15%" align="right">⇧⌘V</td>
    <td width="35%">Markdown 미리보기</td>
    <td width="15%" align="right">⇧⌘T</td>
    <td width="35%">닫은 탭 다시 열기</td>
  </tr>
</table>

명령 팔레트에 모든 명령과 단축키가 표시됩니다. **설정 › 단축키**에서 원하는 대로 바꿀 수 있습니다.

## 소스에서 빌드

Xcode 16 이상에서:

```sh
git clone https://github.com/pokoblin/FlaxEditor.git
cd FlaxEditor
scripts/install.sh
```

Release 버전을 빌드해 `/Applications`에 설치하고 엽니다. UI와 독립된 코어는 자체 테스트가 있는 Swift 패키지입니다: `cd Packages/EditorCore && swift test`

## 라이선스

[MIT](LICENSE). 포함된 테마, 문법, 라이브러리는 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)에 정리되어 있습니다.
