import Foundation

/// Markdown 预览页面：样式（由编辑器主题生成）、页面外壳和同步滚动脚本
public enum MarkdownPreviewPage {
    /// 页面所用的 URL 协议（本地相对路径的图片经它读取）
    public static let scheme = "flaxpreview"
    /// 页面自身的文件名（放在文档所在文件夹下，相对路径据此解析）
    public static let pageName = "__flaxpreview__.html"

    // MARK: 字体与缩放

    /// 正文默认字体
    public static let defaultBodyFonts = "-apple-system, BlinkMacSystemFont, \"Helvetica Neue\", \"PingFang SC\", \"Hiragino Sans\", sans-serif"
    /// 代码默认字体
    public static let defaultCodeFonts = "ui-monospace, SFMono-Regular, Menlo, monospace"

    /// 字体族名 → CSS font-family（family 为 nil 时只用后备字体）
    public static func fontFamily(_ family: String?, fallback: String) -> String {
        guard let family, !family.trimmingCharacters(in: .whitespaces).isEmpty else { return fallback }
        let quoted = family.replacingOccurrences(of: "\\", with: "").replacingOccurrences(of: "\"", with: "")
        return "\"\(quoted)\", \(fallback)"
    }

    /// 工具条放大 / 缩小依次经过的比例
    public static let zoomLevels: [Double] = [0.5, 0.67, 0.75, 0.8, 0.9, 1, 1.1, 1.25, 1.5, 1.75, 2]
    public static let zoomRange: ClosedRange<Double> = 0.5...2

    /// 从 zoom 放大（larger）或缩小一级；已到头时返回 nil
    public static func zoom(from zoom: Double, larger: Bool) -> Double? {
        larger ? zoomLevels.first { $0 > zoom + 0.001 } : zoomLevels.last { $0 < zoom - 0.001 }
    }

    // MARK: 主题样式

    /// 由主题颜色（ThemeFile 的颜色键 → 十六进制）生成的 CSS 变量和记号颜色。
    /// dark 不为 nil 时浅色、深色各一套，按系统外观切换（跟随系统的主题）
    public static func themeCSS(light: [String: String], dark: [String: String]?, codeFont: String, fontSize: Double,
                                bodyFont: String = defaultBodyFonts) -> String {
        let fonts = "--code-font: \(codeFont); --font-size: \(Self.number(fontSize))px; --body-font: \(bodyFont);"
        if let dark {
            return """
            :root { color-scheme: light dark; \(fonts) }
            :root { \(variables(light)) }
            @media (prefers-color-scheme: dark) { :root { \(variables(dark)) } }
            """
        }
        let isDark = (light["background"].flatMap(HexColor.init)?.luminance ?? 1) < 0.5
        return ":root { color-scheme: \(isDark ? "dark" : "light"); \(fonts) \(variables(light)) }"
    }

    private static func number(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
    }

    private static func variables(_ colors: [String: String]) -> String {
        func color(_ key: String, _ fallback: String) -> HexColor {
            colors[key].flatMap(HexColor.init) ?? HexColor(fallback)!
        }
        let background = color("background", "#FFFFFF").opaque
        let text = color("text", "#1F2328").over(background)
        let mix = { (amount: Double) in text.mixed(into: background, amount: amount).string }
        var lines = [
            "--bg: \(background.string)",
            "--fg: \(text.string)",
            "--muted: \(color("comment", mix(0.6)).over(background).string)",
            "--border: \(mix(0.16))",
            "--border-strong: \(mix(0.28))",
            "--code-bg: \(mix(0.065))",
            "--row-bg: \(mix(0.03))",
            "--link: \(color("type", "#0969DA").over(background).string)",
            "--selection: \(color("selection", "#B4D5FE").string)",
            "--alert-note: \(color("function", "#0969DA").over(background).string)",
            "--alert-tip: \(color("string", "#1A7F37").over(background).string)",
            "--alert-important: \(color("keyword", "#8250DF").over(background).string)",
            "--alert-warning: \(color("attribute", "#9A6700").over(background).string)",
            "--alert-caution: \(color("variable", "#CF222E").over(background).string)",
        ]
        for kind in TokenKind.allCases {
            if let value = colors[kind.rawValue] { lines.append("--tk-\(kind.rawValue): \(value)") }
        }
        return lines.joined(separator: "; ") + ";"
    }

    /// 与主题无关的版式
    public static let baseCSS: String = {
        var css = """
        html { -webkit-text-size-adjust: 100%; }
        body {
          margin: 0 auto; padding: 14px 22px 28px; max-width: 880px;
          background: var(--bg); color: var(--fg);
          font: var(--font-size)/1.6 var(--body-font);
          word-wrap: break-word; -webkit-font-smoothing: antialiased;
        }
        ::selection { background: var(--selection); }
        a { color: var(--link); text-decoration: none; }
        a:hover { text-decoration: underline; }
        p, ul, ol, pre, table, blockquote, dl, details, .markdown-alert { margin: 0 0 12px; }
        h1, h2, h3, h4, h5, h6 { margin: 22px 0 10px; font-weight: 600; line-height: 1.25; }
        h1 { font-size: 1.8em; padding-bottom: .25em; border-bottom: 1px solid var(--border); }
        h2 { font-size: 1.45em; padding-bottom: .25em; border-bottom: 1px solid var(--border); }
        h3 { font-size: 1.2em; } h4 { font-size: 1em; } h5 { font-size: .9em; } h6 { font-size: .85em; color: var(--muted); }
        body > :first-child, .fx-b:first-child > :first-child { margin-top: 0; }
        ul, ol { padding-left: 2em; }
        li + li, li > ul, li > ol { margin-top: .2em; }
        li > ul, li > ol, li > p:last-child { margin-bottom: 0; }
        ul.contains-task-list, ol.contains-task-list { padding-left: 1.4em; }
        li.task-list-item { list-style: none; }
        li.task-list-item > input { margin: 0 .4em .2em -1.4em; vertical-align: middle; }
        code, pre { font-family: var(--code-font); }
        code { font-size: .88em; background: var(--code-bg); padding: .12em .36em; border-radius: 4px; }
        pre { background: var(--code-bg); padding: 10px 12px; border-radius: 6px; overflow: auto; line-height: 1.45; }
        pre code { background: none; padding: 0; border-radius: 0; font-size: .88em; white-space: pre; }
        blockquote { margin-left: 0; padding: 0 12px; color: var(--muted); border-left: 3px solid var(--border-strong); }
        hr { height: 1px; border: 0; background: var(--border-strong); margin: 20px 0; }
        table { border-collapse: collapse; display: block; width: max-content; max-width: 100%; overflow: auto; }
        th, td { border: 1px solid var(--border-strong); padding: 5px 10px; }
        th { font-weight: 600; }
        tbody tr:nth-child(2n) { background: var(--row-bg); }
        img { max-width: 100%; }
        kbd { font: .82em var(--code-font); padding: .1em .4em; border: 1px solid var(--border-strong); border-bottom-width: 2px; border-radius: 4px; background: var(--code-bg); }
        .markdown-alert { padding: 4px 12px; border-left: 3px solid var(--alert-color); }
        .markdown-alert > :last-child { margin-bottom: 0; }
        .markdown-alert-title { color: var(--alert-color); font-weight: 600; margin-bottom: 4px; }
        .markdown-alert-note { --alert-color: var(--alert-note); }
        .markdown-alert-tip { --alert-color: var(--alert-tip); }
        .markdown-alert-important { --alert-color: var(--alert-important); }
        .markdown-alert-warning { --alert-color: var(--alert-warning); }
        .markdown-alert-caution { --alert-color: var(--alert-caution); }
        pre.mermaid { white-space: pre; font-size: .88em; }
        .mermaid-diagram { margin: 0 0 16px; text-align: center; overflow-x: auto; }
        .mermaid-diagram svg { max-width: 100%; height: auto; }
        .math-display { display: block; margin: .6em 0; text-align: center; overflow-x: auto; overflow-y: hidden; }
        .math-block { margin: 0 0 16px; }
        .math-error, .mermaid-error { color: var(--alert-caution); }
        """
        for kind in TokenKind.allCases {
            css += "\n.tk-\(kind.rawValue) { color: var(--tk-\(kind.rawValue)); }"
        }
        return css
    }()

    // MARK: 页面

    /// 整页 HTML。页面脚本一律禁止（CSP + WKWebView 设置）；同步滚动的脚本在独立的脚本环境里注入，不受影响。
    public static func html(body: String, themeCSS: String, allowsRemoteImages: Bool) -> String {
        let remote = allowsRemoteImages ? " https: http:" : ""
        let policy = "default-src 'none'; img-src \(scheme): data:\(remote); media-src \(scheme): data:\(remote); style-src 'unsafe-inline'; font-src \(scheme): data:; form-action 'none'"
        return """
        <!DOCTYPE html>
        <html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="\(policy)">
        <meta name="viewport" content="width=device-width">
        <style>\(baseCSS)</style>
        <style id="fx-theme">\(themeCSS)</style>
        </head><body>
        \(body)
        </body></html>
        """
    }

    /// Mermaid 图和 KaTeX 公式的渲染（与 script 同在 defaultClient，库按需另行注入）。
    /// fxRender() 处理页面里还没渲染的元素，fxAddStyle(id, css) 加一段样式。
    public static let richContentScript = """
    (() => {
      if (window.fxRender) return;
      let counter = 0;
      window.fxAddStyle = (id, css) => {
        if (document.getElementById(id)) return;
        const style = document.createElement('style');
        style.id = id;
        style.textContent = css;
        document.head.appendChild(style);
      };
      function isDark() {
        const hex = getComputedStyle(document.documentElement).getPropertyValue('--bg').trim().replace('#', '');
        if (hex.length < 6) return window.matchMedia('(prefers-color-scheme: dark)').matches;
        const [r, g, b] = [0, 2, 4].map((i) => parseInt(hex.substr(i, 2), 16) / 255);
        return 0.2126 * r + 0.7152 * g + 0.0722 * b < 0.5;
      }
      window.fxRender = async () => {
        if (window.katex) {
          for (const el of document.querySelectorAll('.math-inline:not([data-fx]), .math-display:not([data-fx])')) {
            el.setAttribute('data-fx', '1');
            try {
              window.katex.render(el.textContent, el, { displayMode: el.classList.contains('math-display'), throwOnError: false });
            } catch (e) {
              el.classList.add('math-error');
            }
          }
        }
        const diagrams = Array.from(document.querySelectorAll('pre.mermaid:not([data-fx])'));
        if (window.mermaid && diagrams.length) {
          window.mermaid.initialize({ startOnLoad: false, securityLevel: 'strict', theme: isDark() ? 'dark' : 'default',
                                      fontFamily: getComputedStyle(document.body).fontFamily, suppressErrorRendering: true });
          for (const el of diagrams) {
            el.setAttribute('data-fx', '1');
            try {
              const { svg } = await window.mermaid.render('fx-mermaid-' + (++counter), el.textContent);
              if (!el.isConnected) continue;
              const div = document.createElement('div');
              div.className = 'mermaid-diagram';
              for (const name of ['data-l', 'data-le']) {
                if (el.hasAttribute(name)) div.setAttribute(name, el.getAttribute(name));
              }
              div.innerHTML = svg;
              el.replaceWith(div);
            } catch (e) {
              el.classList.add('mermaid-error');
              el.title = String((e && e.message) || e);
            }
          }
        }
        if (window.fx && window.fx.invalidate) window.fx.invalidate();
        return true;
      };
    })();
    """

    /// 内容里有没有要交给 Mermaid / KaTeX 的元素
    public static func richContentNeeds(_ html: String) -> (mermaid: Bool, math: Bool) {
        (html.contains("<pre class=\"mermaid\""), html.contains("class=\"math-"))
    }

    /// 同步滚动与增量更新（注入到 WKContentWorld.defaultClient；消息处理器名 "flax"）
    public static let script = """
    (() => {
      const post = (message) => { try { window.webkit.messageHandlers.flax.postMessage(message); } catch (e) {} };
      let current = [];
      let currentFlat = null;
      let anchors = null;
      let expectedY = null;
      let ignoreUntil = 0;

      const wrap = (block) => '<div class="fx-b" data-s="' + block.s + '">' + block.h + '</div>';

      function absoluteLine(element, attribute) {
        const wrapper = element.closest('.fx-b');
        return (wrapper ? Number(wrapper.dataset.s) : 0) + Number(element.getAttribute(attribute));
      }

      // Anchors mapping source lines to page offsets (sorted by line, y never decreasing)
      function buildAnchors() {
        const scrollY = window.scrollY;
        const points = [];
        for (const element of document.querySelectorAll('[data-l]')) {
          const rect = element.getBoundingClientRect();
          if (rect.width === 0 && rect.height === 0) continue;
          const top = rect.top + scrollY;
          points.push({ line: absoluteLine(element, 'data-l'), y: top });
          points.push({ line: absoluteLine(element, 'data-le') + 1, y: top + rect.height });
        }
        points.sort((a, b) => a.line - b.line || a.y - b.y);
        const result = [{ line: 0, y: 0 }];
        for (const point of points) {
          const last = result[result.length - 1];
          if (point.y < last.y) continue;
          if (point.line === last.line) continue;
          result.push(point);
        }
        anchors = result;
        return result;
      }

      function lineToY(line) {
        const list = anchors || buildAnchors();
        for (let i = list.length - 1; i >= 0; i--) {
          const a = list[i];
          if (a.line <= line) {
            const b = list[i + 1];
            if (!b) return a.y;
            return a.y + (b.y - a.y) * (line - a.line) / (b.line - a.line);
          }
        }
        return 0;
      }

      function yToLine(y) {
        const list = anchors || buildAnchors();
        for (let i = list.length - 1; i >= 0; i--) {
          const a = list[i];
          if (a.y <= y) {
            const b = list[i + 1];
            if (!b || b.y === a.y) return a.line;
            return a.line + (b.line - a.line) * (y - a.y) / (b.y - a.y);
          }
        }
        return 0;
      }

      function scrollProgrammatically(y) {
        const max = Math.max(0, document.documentElement.scrollHeight - window.innerHeight);
        const target = Math.round(Math.max(0, Math.min(max, y)));
        if (Math.abs(window.scrollY - target) < 1) return;
        expectedY = target;
        ignoreUntil = performance.now() + 120;
        window.scrollTo(0, target);
      }

      window.addEventListener('scroll', () => {
        const y = window.scrollY;
        if (expectedY !== null && Math.abs(y - expectedY) < 2) { expectedY = null; return; }
        if (performance.now() < ignoreUntil) return;
        expectedY = null;
        const atBottom = y + window.innerHeight >= document.documentElement.scrollHeight - 2;
        post({ type: 'scroll', line: yToLine(y), atBottom: atBottom, atTop: y <= 0 });
      }, { passive: true });

      const invalidate = () => { anchors = null; };
      window.addEventListener('resize', invalidate);
      document.addEventListener('load', invalidate, true);

      window.fx = {
        update(payload) {
          const body = document.body;
          const keepY = window.scrollY;
          const next = payload.blocks.map((b) => b.h);
          if (payload.flat || currentFlat !== false || body.children.length !== current.length) {
            body.innerHTML = payload.flat ? next.join('\\n') : payload.blocks.map(wrap).join('\\n');
            window.scrollTo(0, keepY);
          } else {
            let prefix = 0;
            while (prefix < current.length && prefix < next.length && current[prefix] === next[prefix]) prefix++;
            let suffix = 0;
            while (suffix < current.length - prefix && suffix < next.length - prefix &&
                   current[current.length - 1 - suffix] === next[next.length - 1 - suffix]) suffix++;
            const children = body.children;
            for (let i = current.length - suffix - 1; i >= prefix; i--) children[i].remove();
            if (prefix < next.length - suffix) {
              const template = document.createElement('template');
              template.innerHTML = payload.blocks.slice(prefix, next.length - suffix).map(wrap).join('');
              body.insertBefore(template.content, children[prefix] || null);
            }
            for (let i = 0; i < payload.blocks.length; i++) {
              const start = String(payload.blocks[i].s);
              if (children[i].dataset.s !== start) children[i].dataset.s = start;
            }
          }
          current = next;
          currentFlat = payload.flat;
          anchors = null;
        },
        setCSS(css) {
          document.getElementById('fx-theme').textContent = css;
          anchors = null;
        },
        scrollToLine(line, atBottom) {
          if (atBottom) {
            scrollProgrammatically(document.documentElement.scrollHeight);
          } else {
            scrollProgrammatically(line <= 0 ? 0 : lineToY(line));
          }
        },
        topLine() { return yToLine(window.scrollY); },
        invalidate() { anchors = null; },
        scrollY() { return window.scrollY; },
        setScrollY(y) { scrollProgrammatically(y); },
      };
      // Content already in the page (after a reload) counts as displayed blocks
      current = Array.from(document.body.children).map((element) => element.classList.contains('fx-b') ? element.innerHTML : null);
      currentFlat = current.length > 0 && current.every((html) => html !== null) ? false : null;
      post({ type: 'ready' });
    })();
    """
}

extension HexColor {
    /// 去掉透明度
    var opaque: HexColor { HexColor(red: red, green: green, blue: blue, alpha: 1) }

    /// 叠在背景上后的不透明颜色
    func over(_ background: HexColor) -> HexColor {
        guard alpha < 1 else { return self }
        return HexColor(red: red * alpha + background.red * (1 - alpha),
                        green: green * alpha + background.green * (1 - alpha),
                        blue: blue * alpha + background.blue * (1 - alpha), alpha: 1)
    }

    /// 按 amount（0…1）把自己混进 base
    func mixed(into base: HexColor, amount: Double) -> HexColor {
        HexColor(red: base.red + (red - base.red) * amount, green: base.green + (green - base.green) * amount,
                 blue: base.blue + (blue - base.blue) * amount, alpha: 1)
    }
}
