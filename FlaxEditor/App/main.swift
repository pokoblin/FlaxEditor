import AppKit

// 纯代码启动（不使用 storyboard / xib）
let app = NSApplication.shared
// 最先创建的 NSDocumentController 实例会成为 shared
_ = DocumentController()
let appDelegate = AppDelegate()
app.delegate = appDelegate
app.run()
