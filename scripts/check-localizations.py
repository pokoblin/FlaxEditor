#!/usr/bin/env python3
"""检查界面文字的翻译是否完整。

- 源码（FlaxEditor/ 与 EditorCore）里的 String(localized:) 和 L(...) 键都在 Localizable.xcstrings 里
- 快捷指令动作（AppIntents）的标题、说明、摘要和错误也一样，Siri 短语在 AppShortcuts/*.lproj 里
- 每个键都有 LANGUAGES 里各语言的译文（英文为空的键译文也可以为空），且格式占位符（%@、%lld …）的个数和种类与英文一致
- Swift 字符串字面量里不再有直接写死的中日韩文（注释不算）

用法：scripts/check-localizations.py（有问题时列出并以非零状态退出）
"""
import json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOG = os.path.join(ROOT, "FlaxEditor", "Localizable.xcstrings")
LANGUAGES = ["ja", "zh-Hans", "zh-Hant", "ko", "fr", "de", "es", "it", "pt-BR", "ru"]
SPEC = re.compile(r"%(?:(\d+)\$)?(lld|ld|d|@|lf|f|llu|lu|u)")
CJK = re.compile(r"[぀-ヿ一-鿿가-힯]")
INTENT_TEXT = r'(?:\btitle: LocalizedStringResource = |\btypeDisplayRepresentation: TypeDisplayRepresentation = |\bIntentDescription\(|@Parameter\(title: |\bSummary\(|\bshortTitle: |: return )"'
# 语言选单里各语言用自己的写法，不翻译
NATIVE_NAMES = {'"日本語"', '"简体中文"', '"繁體中文"', '"한국어"'}
# 这些文件里的中日韩文是数据（如常用字表），不是界面文字
DATA_FILES = {"Packages/EditorCore/Sources/EditorCore/TextPlausibility.swift"}


def literals(src):
    """Swift 字符串字面量（跳过注释），返回字面量原文"""
    i, n, out = 0, len(src), []
    while i < n:
        if src.startswith("//", i):
            j = src.find("\n", i); i = n if j < 0 else j; continue
        if src.startswith("/*", i):
            j = src.find("*/", i + 2); i = n if j < 0 else j + 2; continue
        if src.startswith('"""', i):
            j = src.find('"""', i + 3)
            if j < 0: break
            out.append(src[i:j + 3]); i = j + 3; continue
        if src.startswith('#"', i):
            j = src.find('"#', i + 2)
            if j < 0: break
            out.append(src[i:j + 2]); i = j + 2; continue
        if src[i] == '"':
            j = i + 1
            while j < n and src[j] not in '"\n':
                if src.startswith("\\(", j):
                    k, depth = j + 2, 1
                    while k < n and depth:
                        if src[k] == '"':
                            k += 1
                            while k < n and src[k] != '"':
                                k += 2 if src[k] == "\\" else 1
                        elif src[k] == "(": depth += 1
                        elif src[k] == ")": depth -= 1
                        k += 1
                    j = k; continue
                j += 2 if src[j] == "\\" else 1
            out.append(src[i:j + 1]); i = j + 1; continue
        i += 1
    return out


def key_pattern(body):
    """字面量内容 → 匹配字符串表键的正则（插值处可以是任意格式占位符）"""
    body = re.sub(r"\\\(\\\.\$(\w+)\)", r"${\1}", body)  # 快捷指令摘要里的参数
    out, i, n = "", 0, len(body)
    while i < n:
        if body.startswith("\\(", i):
            k, depth = i + 2, 1
            while k < n and depth:
                if body[k] == '"':
                    k += 1
                    while k < n and body[k] != '"':
                        k += 2 if body[k] == "\\" else 1
                elif body[k] == "(": depth += 1
                elif body[k] == ")": depth -= 1
                k += 1
            out += SPEC.pattern; i = k; continue
        if body[i] == "\\" and i + 1 < n:
            out += re.escape({"n": "\n", "t": "\t"}.get(body[i + 1], body[i + 1])); i += 2; continue
        out += re.escape(body[i]); i += 1
    return out


def specs(text):
    found = SPEC.findall(text)
    if any(pos for pos, _ in found):
        return sorted((int(pos or 0), kind) for pos, kind in found)
    return [(i + 1, kind) for i, (_, kind) in enumerate(found)]


def main():
    strings = json.load(open(CATALOG, encoding="utf-8"))["strings"]
    problems = []

    for key, entry in strings.items():
        locs = entry.get("localizations", {})
        source = locs.get("en", {}).get("stringUnit", {}).get("value", key)
        for lang in LANGUAGES:
            value = locs.get(lang, {}).get("stringUnit", {}).get("value")
            if value is None or (not value and source):
                problems.append(f"缺少 {lang} 译文：{key!r}")
            elif [k for _, k in specs(value)] != [k for _, k in specs(source)] and sorted(k for _, k in specs(value)) != sorted(k for _, k in specs(source)):
                problems.append(f"{lang} 占位符与英文不一致：{key!r} → {value!r}")

    for folder in ["FlaxEditor", "Packages/EditorCore/Sources"]:
        for dirpath, _, files in os.walk(os.path.join(ROOT, folder)):
            for name in files:
                if not name.endswith(".swift"): continue
                path = os.path.join(dirpath, name)
                src = open(path, encoding="utf-8").read()
                rel = os.path.relpath(path, ROOT)
                for lit in ([] if rel in DATA_FILES else literals(src)):
                    if CJK.search(lit) and lit not in NATIVE_NAMES:
                        problems.append(f"{rel}：写死的中日文 {lit[:60]}")
                uses = list(re.finditer(r'(?:String\(localized:\s*|\bL\(\s*)"', src))
                if "import AppIntents" in src:  # 快捷指令动作的文字（LocalizedStringResource 字面量）
                    uses += re.finditer(INTENT_TEXT, src)
                for match in uses:
                    start = match.end() - 1
                    lit = next((l for l in literals(src[start:start + 2000])), None)
                    if not lit or lit.startswith('"""'): continue
                    body = lit[1:-1]
                    if re.search(r'defaultValue:', src[start:start + len(lit) + 80]) and not "\\(" in body:
                        if body in strings: continue
                    pattern = re.compile(key_pattern(body))
                    if not any(pattern.fullmatch(k) for k in strings):
                        problems.append(f"{rel}：字符串表里没有 {body!r}")

    # Siri 短语：AppShortcuts.strings（部署目标低于 macOS 14，不能用字符串目录）
    intents = open(os.path.join(ROOT, "FlaxEditor", "App", "ShortcutsIntents.swift"), encoding="utf-8").read()
    phrases = {p.replace("\\(.applicationName)", "${applicationName}") for p in re.findall(r'phrases: \["([^"]*)"\]', intents)}
    for lang in ["en"] + LANGUAGES:
        path = os.path.join(ROOT, "FlaxEditor", "AppShortcuts", f"{lang}.lproj", "AppShortcuts.strings")
        table = dict(re.findall(r'"([^"]*)" = "([^"]*)";', open(path, encoding="utf-8").read())) if os.path.exists(path) else {}
        for phrase in phrases | set(table):
            if phrase not in phrases or "${applicationName}" not in table.get(phrase, ""):
                problems.append(f"{lang} 的 Siri 短语缺少、多余或没有应用名称：{phrase!r}")

    for p in problems: print(p)
    print(f"{len(strings)} 个键，{len(LANGUAGES)} 种翻译，{'发现 %d 个问题' % len(problems) if problems else '没有缺失'}")
    sys.exit(1 if problems else 0)


main()
