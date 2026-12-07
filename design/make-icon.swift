#!/usr/bin/env swift
// FlaxEditor 的 App 图标：用 CoreGraphics 按 1024×1024 的画布绘制（矢量路径），再导出各尺寸 PNG。
// 构图：深蓝圆角方形底板（macOS 图标网格：824×824，圆角 185，带投影）上斜放一张亚麻纸，
// 纸上是几行彩色「代码」和文本光标；右下角一朵亚麻花（flax 的蓝色五瓣花）压在纸角上。
//
// 用法：swift design/make-icon.swift [输出目录]
//   默认输出到 FlaxEditor/Assets.xcassets/AppIcon.appiconset，并在 design/ 下保留 1024 的预览图
import AppKit
import CoreGraphics

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let output = CommandLine.arguments.count > 1
    ? URL(fileURLWithPath: CommandLine.arguments[1])
    : root.appendingPathComponent("FlaxEditor/Assets.xcassets/AppIcon.appiconset")

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func linear(_ ctx: CGContext, _ colors: [CGColor], from: CGPoint, to: CGPoint) {
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil)!
    ctx.drawLinearGradient(gradient, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

func radial(_ ctx: CGContext, _ colors: [CGColor], center: CGPoint, radius: CGFloat) {
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil)!
    ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [.drawsAfterEndLocation])
}

/// 画在 1024×1024 坐标系里（y 向上）
func drawIcon(_ ctx: CGContext) {
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // 底板投影
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: color(0x000000, 0.35))
    ctx.addPath(bodyPath); ctx.setFillColor(color(0x24366E)); ctx.fillPath()
    ctx.restoreGState()

    // 底板：自上而下的深蓝渐变 + 顶部高光
    ctx.saveGState()
    ctx.addPath(bodyPath); ctx.clip()
    linear(ctx, [color(0x4A6CC2), color(0x2A3E80), color(0x1A2756)], from: CGPoint(x: 512, y: 924), to: CGPoint(x: 512, y: 100))
    radial(ctx, [color(0xFFFFFF, 0.22), color(0xFFFFFF, 0)], center: CGPoint(x: 360, y: 900), radius: 620)
    ctx.restoreGState()
    // 内描边，边缘更有立体感
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: body.insetBy(dx: 2, dy: 2), cornerWidth: 183, cornerHeight: 183, transform: nil))
    ctx.setStrokeColor(color(0xFFFFFF, 0.18)); ctx.setLineWidth(4); ctx.strokePath()
    ctx.restoreGState()

    // 亚麻纸：略微倾斜，带投影、渐变和细密的织纹
    ctx.saveGState()
    ctx.translateBy(x: 486, y: 528)
    ctx.rotate(by: 7 * .pi / 180)
    let sheet = CGRect(x: -250, y: -300, width: 500, height: 600)
    let sheetPath = CGPath(roundedRect: sheet, cornerWidth: 34, cornerHeight: 34, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 8, height: -22), blur: 36, color: color(0x000000, 0.45))
    ctx.addPath(sheetPath); ctx.setFillColor(color(0xF6EEDB)); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(sheetPath); ctx.clip()
    linear(ctx, [color(0xFFFBF1), color(0xF3E8CF), color(0xE6D6B2)], from: CGPoint(x: -250, y: 300), to: CGPoint(x: 250, y: -300))
    ctx.setLineWidth(1.6)
    var x = sheet.minX
    while x < sheet.maxX { // 经线
        ctx.move(to: CGPoint(x: x, y: sheet.minY)); ctx.addLine(to: CGPoint(x: x, y: sheet.maxY)); x += 7
    }
    ctx.setStrokeColor(color(0x8A6B3A, 0.06)); ctx.strokePath()
    var y = sheet.minY
    while y < sheet.maxY { // 纬线
        ctx.move(to: CGPoint(x: sheet.minX, y: y)); ctx.addLine(to: CGPoint(x: sheet.maxX, y: y)); y += 7
    }
    ctx.setStrokeColor(color(0x8A6B3A, 0.05)); ctx.strokePath()
    // 纸面顶部的反光
    linear(ctx, [color(0xFFFFFF, 0.55), color(0xFFFFFF, 0)], from: CGPoint(x: 0, y: 300), to: CGPoint(x: 0, y: 120))

    // 代码行：(缩进, 宽度, 颜色)
    let lines: [(CGFloat, CGFloat, UInt32)] = [
        (0, 210, 0xB84FC8), (0, 120, 0x3E6FD8),
        (1, 250, 0xD9822B), (2, 170, 0x4F9A3E),
        (2, 230, 0x3E6FD8), (1, 90, 0x9A8F7E),
        (0, 300, 0xB84FC8),
    ]
    for (index, line) in lines.enumerated() {
        let top = sheet.maxY - 92 - CGFloat(index) * 66
        let rect = CGRect(x: sheet.minX + 60 + line.0 * 44, y: top - 30, width: line.1, height: 30)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 15, cornerHeight: 15, transform: nil))
        ctx.setFillColor(color(line.2, 0.9)); ctx.fillPath()
    }
    // 文本光标：停在第 4 行末尾
    let caretTop = sheet.maxY - 92 - 3 * 66 + 12
    let caret = CGRect(x: sheet.minX + 60 + 2 * 44 + 170 + 18, y: caretTop - 56, width: 13, height: 58)
    ctx.addPath(CGPath(roundedRect: caret, cornerWidth: 6.5, cornerHeight: 6.5, transform: nil))
    ctx.setFillColor(color(0x1F3C9A)); ctx.fillPath()
    ctx.restoreGState()
    ctx.restoreGState()

    // 亚麻茎叶
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 4, height: -10), blur: 18, color: color(0x000000, 0.35))
    let stem = CGMutablePath()
    stem.move(to: CGPoint(x: 600, y: 112))
    stem.addCurve(to: CGPoint(x: 720, y: 300), control1: CGPoint(x: 640, y: 170), control2: CGPoint(x: 690, y: 230))
    ctx.addPath(stem)
    ctx.setStrokeColor(color(0x5E9C45)); ctx.setLineWidth(16); ctx.setLineCap(.round); ctx.strokePath()
    let leaf = CGMutablePath()
    leaf.move(to: CGPoint(x: 640, y: 180))
    leaf.addQuadCurve(to: CGPoint(x: 548, y: 262), control: CGPoint(x: 560, y: 190))
    leaf.addQuadCurve(to: CGPoint(x: 640, y: 180), control: CGPoint(x: 630, y: 250))
    ctx.addPath(leaf); ctx.setFillColor(color(0x6DAE51)); ctx.fillPath()
    ctx.restoreGState()

    // 亚麻花：五片花瓣，每片有渐变和脉纹
    let center = CGPoint(x: 724, y: 316)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 6, height: -14), blur: 26, color: color(0x0B1433, 0.5))
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    for petal in 0..<5 {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: CGFloat(petal) * 2 * .pi / 5 + 0.25)
        let shape = CGMutablePath()
        shape.move(to: .zero)
        shape.addCurve(to: CGPoint(x: 0, y: 150), control1: CGPoint(x: -92, y: 40), control2: CGPoint(x: -88, y: 150))
        shape.addCurve(to: .zero, control1: CGPoint(x: 88, y: 150), control2: CGPoint(x: 92, y: 40))
        ctx.addPath(shape); ctx.clip()
        radial(ctx, [color(0x2E4FBF), color(0x5D84EC), color(0xA9C3FF)], center: .zero, radius: 160)
        // 花瓣边缘的高光
        linear(ctx, [color(0xFFFFFF, 0), color(0xFFFFFF, 0.28)], from: CGPoint(x: 0, y: 60), to: CGPoint(x: 0, y: 150))
        ctx.setStrokeColor(color(0x24399A, 0.35)); ctx.setLineWidth(3)
        for vein in [-0.32, 0.0, 0.32] {
            ctx.move(to: CGPoint(x: 0, y: 18))
            ctx.addQuadCurve(to: CGPoint(x: CGFloat(vein) * 150, y: 128), control: CGPoint(x: CGFloat(vein) * 40, y: 70))
        }
        ctx.strokePath()
        ctx.restoreGState()
    }
    // 花心
    ctx.addEllipse(in: CGRect(x: center.x - 30, y: center.y - 30, width: 60, height: 60))
    ctx.saveGState(); ctx.clip()
    radial(ctx, [color(0xFFF3A6), color(0xE9C64A), color(0xB89222)], center: CGPoint(x: center.x - 8, y: center.y + 8), radius: 40)
    ctx.restoreGState()
    ctx.endTransparencyLayer()
    ctx.restoreGState()
}

func render(size: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: size, height: size)
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    let ctx = context.cgContext
    ctx.interpolationQuality = .high
    ctx.setShouldAntialias(true)
    ctx.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    drawIcon(ctx)
    context.flushGraphics()
    return rep.representation(using: .png, properties: [:])!
}

try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try render(size: pixels).write(to: output.appendingPathComponent(name))
        images.append(["idiom": "mac", "scale": "\(scale)x", "size": "\(points)x\(points)", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: output.appendingPathComponent("Contents.json"))
try render(size: 1024).write(to: root.appendingPathComponent("design/AppIcon-1024.png"))
print("wrote \(images.count) images to \(output.path)")
