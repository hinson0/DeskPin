import ApplicationServices
import Foundation

enum AXPermission {
    static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    @discardableResult
    static func ensureTrusted() -> Bool {
        // The literal is the public value of kAXTrustedCheckOptionPrompt. Using
        // it avoids Swift 6 treating the imported C global as mutable state.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static let instructions = """
    DeskPin（桌钉）需要「辅助功能」权限来查看和调整窗口位置。
    请前往：系统设置 → 隐私与安全性 → 辅助功能，开启 DeskPin（或在终端运行时开启当前终端），然后重试。
    """
}
