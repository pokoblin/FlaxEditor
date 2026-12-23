import XCTest
@testable import EditorCore

final class ThemesAndFontsTests: XCTestCase {
    private func linear(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }

    private func luminance(_ color: HexColor) -> Double {
        0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
    }

    private func contrast(_ a: HexColor, _ b: HexColor) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    func testBuiltInThemesAreComplete() throws {
        let directory = try XCTUnwrap(BuiltInThemes.directory)
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path).filter { $0.hasSuffix(".json") }
        XCTAssertEqual(Set(files), Set(BuiltInThemes.order.map { $0 + ".json" }), "目录里的文件与顺序表一致")
        let themes = BuiltInThemes.load()
        XCTAssertEqual(themes.map(\.id), BuiltInThemes.order)
        XCTAssertEqual(Set(themes.map(\.file.name)).count, themes.count, "名称不重复")
        for (id, file) in themes {
            let keys = Set(file.colors.keys)
            XCTAssertEqual(Set(ThemeFile.allKeys).subtracting(keys), [], "\(id) 颜色键齐全")
            XCTAssertEqual(keys.subtracting(ThemeFile.allKeys).subtracting(ThemeFile.chromeKeys), [], "\(id) 没有多余的键")
            for (key, value) in file.colors {
                XCTAssertNotNil(HexColor(value), "\(id).\(key) = \(value)")
            }
            let appearance = try XCTUnwrap(file.appearance, id)
            XCTAssertTrue(["light", "dark"].contains(appearance), id)
            let background = try XCTUnwrap(HexColor(file.colors["background"]!))
            XCTAssertEqual(appearance == "dark", background.luminance < 0.5, "\(id) 深浅与背景一致")
        }
    }

    func testBuiltInThemesTextContrast() throws {
        // WCAG 对比度：正文 ≥ 4.5；语法色保持各项目公开的调色板，Solarized、Catppuccin Latte 等本身偏低，只设底线 2.2（注释 2.0）
        for (id, file) in BuiltInThemes.load() {
            let background = HexColor(file.colors["background"]!)!
            XCTAssertGreaterThanOrEqual(contrast(HexColor(file.colors["text"]!)!, background), 4.5, "\(id) text")
            for key in ThemeFile.syntaxKeys {
                let minimum = key == "comment" ? 2.0 : 2.2
                XCTAssertGreaterThanOrEqual(contrast(HexColor(file.colors[key]!)!, background), minimum, "\(id) \(key)")
            }
        }
    }

    func testFlaxThemes() throws {
        // FlaxEditor 自己的配色：界面颜色不靠推算，语法色全部达到 WCAG AA
        let themes = BuiltInThemes.load().filter { $0.id.hasPrefix("flax-") }
        XCTAssertEqual(themes.count, 4)
        for (id, file) in themes {
            XCTAssertTrue(file.name.hasPrefix("Flax "), id)
            XCTAssertEqual(Set(ThemeFile.chromeKeys).subtracting(file.colors.keys), [], "\(id) 界面颜色键齐全")
            let background = try XCTUnwrap(HexColor(file.colors["background"]!))
            for key in ThemeFile.syntaxKeys {
                let color = try XCTUnwrap(file.colors[key].flatMap(HexColor.init), "\(id) \(key)")
                XCTAssertGreaterThanOrEqual(contrast(color, background), 4.5, "\(id) \(key)")
            }
        }
    }

    func testThemeDefaults() throws {
        XCTAssertEqual(ThemeDefaults.resolve(stored: nil, hasPreviousUse: false), .flaxBloom, "第一次使用")
        XCTAssertEqual(ThemeDefaults.resolve(stored: nil, hasPreviousUse: true), .classic, "从旧版本升级")
        XCTAssertEqual(ThemeDefaults.resolve(stored: "flaxBloom", hasPreviousUse: true), .flaxBloom, "第二次启动不变")
        XCTAssertEqual(ThemeDefaults.resolve(stored: "classic", hasPreviousUse: true), .classic)
        let themes = Dictionary(uniqueKeysWithValues: BuiltInThemes.load().map { ($0.id, $0.file) })
        XCTAssertEqual(try XCTUnwrap(themes[ThemeDefaults.flaxBloom.lightTheme]).appearance, "light")
        XCTAssertEqual(try XCTUnwrap(themes[ThemeDefaults.flaxBloom.darkTheme]).appearance, "dark")
    }

    func testFontWeight() {
        XCTAssertEqual(FontWeight.values, [100, 200, 300, 400, 500, 600, 700, 800, 900])
        XCTAssertEqual(FontWeight.name(of: 400), "Regular")
        XCTAssertEqual(FontWeight.name(of: 700), "Bold")
        XCTAssertEqual(FontWeight.clamp(0), 100)
        XCTAssertEqual(FontWeight.clamp(649), 600)
        XCTAssertEqual(FontWeight.clamp(2000), 900)
        for value in FontWeight.values {
            XCTAssertEqual(FontWeight.cssWeight(fromCoreText: FontWeight.coreTextWeight(value)), value)
        }
        XCTAssertEqual(FontWeight.cssWeight(fromCoreText: 0.05), 400)
        XCTAssertEqual(FontWeight.nearest(100, in: [300, 400, 700]), 300)
        XCTAssertEqual(FontWeight.nearest(600, in: [400, 700]), 700)
        XCTAssertEqual(FontWeight.nearest(500, in: [400, 600]), 600, "等距且目标偏粗时取粗的")
        XCTAssertEqual(FontWeight.nearest(300, in: [200, 400]), 200, "等距且目标偏细时取细的")
        XCTAssertNil(FontWeight.nearest(400, in: []))
    }

    func testFontFamilyFilter() {
        let families = ["Andale Mono", "Courier New", "JetBrains Mono", "Menlo", "Monaco", "SF Mono"]
        XCTAssertEqual(FontFamilyFilter.filter(families, query: ""), families)
        XCTAssertEqual(FontFamilyFilter.filter(families, query: "mon"), ["Monaco", "Andale Mono", "JetBrains Mono", "SF Mono"])
        XCTAssertEqual(FontFamilyFilter.filter(families, query: "MENLO").first, "Menlo")
        XCTAssertEqual(FontFamilyFilter.filter(families, query: "sfmono"), ["SF Mono"])
        XCTAssertEqual(FontFamilyFilter.filter(families, query: "xyz"), [])
        XCTAssertEqual(FontFamilyFilter.filter(families, query: "jbm"), ["JetBrains Mono"], "按词首模糊匹配")
        XCTAssertEqual(FontFamilyFilter.filter(families, query: "men").first, "Menlo")
    }
}
