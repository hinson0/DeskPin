import AppKit
import SwiftUI

@MainActor
final class MainWindowController: NSWindowController, NSWindowDelegate {
    private let viewModel: DeskPinViewModel
    private let onDidBecomeKey: () -> Void

    init(viewModel: DeskPinViewModel, onDidBecomeKey: @escaping () -> Void) {
        self.viewModel = viewModel
        self.onDidBecomeKey = onDidBecomeKey

        let rootView = DeskPinMainView(viewModel: viewModel)
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.sizingOptions = []

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 860, height: 568),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "DeskPin"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 780, height: 540)
        window.contentMinSize = NSSize(width: 780, height: 540)
        window.backgroundColor = DeskPinTheme.groundNS
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.contentViewController = hostingController
        window.setContentSize(NSSize(width: 860, height: 568))
        window.center()

        super.init(window: window)
        window.delegate = self
    }

    func applyAppearance(_ preference: AppAppearance) {
        window?.appearance = preference.nsAppearance
        window?.backgroundColor = DeskPinTheme.groundNS
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var isVisibleOnScreen: Bool {
        window?.isVisible == true
    }

    func showAndFocus() {
        guard let window else { return }
        let wasVisible = window.isVisible
        if wasVisible && !window.isOnActiveSpace {
            // Detach from the previous Space before activating so macOS never
            // drags the user back to the Space where the window last lived.
            window.orderOut(nil)
        }
        let onLiveScreen = NSScreen.screens.contains {
            $0.visibleFrame.intersects(window.frame)
        }
        if !wasVisible || !onLiveScreen {
            window.center()
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    func toggleVisibility() {
        guard let window else { return }
        if window.isVisible && window.isOnActiveSpace && NSApp.isActive && window.isKeyWindow {
            window.orderOut(nil)
        } else {
            showAndFocus()
        }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        onDidBecomeKey()
    }
}
