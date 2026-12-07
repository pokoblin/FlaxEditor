import AppKit
import EditorCore

/// 导出 PDF 保存面板下方的选项：正文字体、代码字体、字号
final class PDFExportOptionsView: NSView {
    private let bodyPicker = FontFamilyPicker(nilTitle: String(localized: "System Font"),
                                              monospacedOnlyKey: "pdfExportBodyFontPickerMonospacedOnly", monospacedOnlyDefault: false)
    private let codePicker = FontFamilyPicker(nilTitle: String(localized: "Same as Editor"))
    private let sizePopUp = NSPopUpButton()

    var options: MarkdownPDFOptions {
        let index = sizePopUp.indexOfSelectedItem
        let size = MarkdownPDFExport.fontSizes.indices.contains(index) ? MarkdownPDFExport.fontSizes[index] : MarkdownPDFExport.defaultFontSize
        return MarkdownPDFOptions(bodyFont: bodyPicker.selection, codeFont: codePicker.selection, fontSize: size)
    }

    init(options: MarkdownPDFOptions) {
        super.init(frame: .zero)
        bodyPicker.selection = options.bodyFont
        codePicker.selection = options.codeFont
        for size in MarkdownPDFExport.fontSizes {
            let number = size == size.rounded() ? String(Int(size)) : String(size)
            sizePopUp.addItem(withTitle: number + " pt")
        }
        sizePopUp.selectItem(at: MarkdownPDFExport.fontSizes.firstIndex(of: options.fontSize)
            ?? MarkdownPDFExport.fontSizes.firstIndex(of: MarkdownPDFExport.defaultFontSize) ?? 0)

        func label(_ text: String) -> NSTextField {
            let field = NSTextField(labelWithString: text)
            field.alignment = .right
            return field
        }
        let grid = NSGridView(views: [
            [label(String(localized: "Body Font:")), bodyPicker],
            [label(String(localized: "Code Font:")), codePicker],
            [label(String(localized: "Font Size:")), sizePopUp],
        ])
        grid.rowSpacing = 8
        grid.columnSpacing = 8
        grid.column(at: 0).xPlacement = .trailing
        grid.rowAlignment = .firstBaseline
        grid.translatesAutoresizingMaskIntoConstraints = false
        addSubview(grid)
        NSLayoutConstraint.activate([
            bodyPicker.widthAnchor.constraint(equalToConstant: 240),
            codePicker.widthAnchor.constraint(equalToConstant: 240),
            grid.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            grid.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14),
            grid.centerXAnchor.constraint(equalTo: centerXAnchor),
            grid.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 20),
        ])
        setFrameSize(fittingSize)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
