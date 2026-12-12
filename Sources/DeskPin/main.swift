import AppKit
import Darwin
import Foundation

private func printHelp() {
    print("""
    DeskPin（桌钉）— 多屏多桌面窗口布局保存与自动恢复工具

    用法：
      DeskPin                     启动菜单栏常驻应用
      DeskPin --save              保存当前桌面的可见窗口布局
      DeskPin --restore           按「快捷键目标」设置恢复布局
      DeskPin --restore laptop    恢复主屏单屏布局
      DeskPin --restore multi     恢复当前外接屏组合的多屏布局
      DeskPin --list              列出当前桌面、显示器及可见标准窗口坐标
      DeskPin --help              显示此帮助信息

    全局快捷键：⌃⌥⌘S 保存当前桌面，⌃⌥⌘R 恢复布局。
    """)
}

private func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

private func requireAccessibility() {
    guard !AXPermission.isTrusted else { return }
    FileHandle.standardError.write(Data((AXPermission.instructions + "\n").utf8))
    exit(2)
}

let arguments = Array(CommandLine.arguments.dropFirst())
if let command = arguments.first {
    switch command {
    case "--help", "-h":
        printHelp()
        exit(0)

    case "--list":
        requireAccessibility()
        do {
            print(try CaptureEngine.listDescription())
            exit(0)
        } catch {
            fail("DeskPin 列出窗口失败：\(error.localizedDescription)")
        }

    case "--save":
        requireAccessibility()
        do {
            let store = LayoutStore()
            let result = try CaptureEngine.captureAndSave(store: store)
            let destination = switch result.slot {
            case .laptop:
                "主屏布局"
            case .multiDisplay(let count):
                "多屏布局（\(count) 台外接显示器）"
            }
            let spaceTag = result.spaceIndex.map { "桌面 \($0) " } ?? ""
            print("已保存 \(spaceTag)\(result.capturedWindowCount) 个窗口（共保留 \(result.totalWindowCount) 个窗口）-> \(destination)")
            print(store.fileURL.path)
            exit(0)
        } catch {
            fail("DeskPin 保存布局失败：\(error.localizedDescription)")
        }

    case "--restore":
        requireAccessibility()
        let target: RestoreTarget
        switch arguments.dropFirst().first {
        case nil:
            do {
                target = try RestoreEngine.shortcutTarget()
            } catch {
                fail("DeskPin 恢复布局失败：\(error.localizedDescription)")
            }
        case "laptop":
            target = .laptop
        case "multi":
            target = .multiDisplay
        case let other?:
            FileHandle.standardError.write(Data("未知的恢复目标：\(other)\n".utf8))
            printHelp()
            exit(1)
        }
        let configuration = DisplayConfiguration.current()
        let spaceLocation = SpaceDetector.currentSpaceLocation(
            preferredDisplayUUID: configuration.builtIn?.info.uuid
        )
        let report = RestoreEngine.restore(
            target: target,
            spaceLocation: spaceLocation,
            preloadedConfiguration: configuration
        )
        print(report)
        exit(report.applied && report.failed == 0 ? 0 : 1)

    default:
        FileHandle.standardError.write(
            Data("未知参数：\(command)\n".utf8)
        )
        printHelp()
        exit(1)
    }
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.run()
