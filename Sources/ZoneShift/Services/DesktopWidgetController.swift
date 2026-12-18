import AppKit
import SwiftUI

@MainActor
final class DesktopWidgetController: NSObject, NSWindowDelegate {
    private var panel: NSPanel?
    private weak var store: ZoneShiftStore?
    private var openMainWindow: () -> Void

    init(store: ZoneShiftStore, openMainWindow: @escaping () -> Void) {
        self.store = store
        self.openMainWindow = openMainWindow
        super.init()
    }

    func syncWithConfig() {
        guard let store else { return }
        if store.config.showDesktopWidget {
            showWidget()
            applyWindowLevel(pinMode: store.config.widgetPinMode)
        } else {
            hideWidget()
        }
    }

    private func showWidget() {
        guard let store else { return }

        if let existing = panel {
            existing.orderFront(nil)
            return
        }

        let hostingView = NSHostingView(
            rootView: DesktopWidgetView(
                store: store,
                openMainWindow: openMainWindow,
                closeWidget: { [weak store] in
                    store?.config.showDesktopWidget = false
                }
            )
        )
        hostingView.sizingOptions = [.intrinsicContentSize]

        let newPanel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 316, height: 220),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = false // SwiftUI view draws its own crisp shadow on the rounded card
        newPanel.isMovableByWindowBackground = true
        newPanel.hidesOnDeactivate = false
        newPanel.contentView = hostingView
        newPanel.delegate = self

        // Position at saved coordinates or top-right corner of main screen
        if let x = store.config.widgetOriginX, let y = store.config.widgetOriginY {
            newPanel.setFrameOrigin(NSPoint(x: x, y: y))
        } else if let screen = NSScreen.main {
            let visible = screen.visibleFrame
            let origin = NSPoint(
                x: visible.maxX - 336,
                y: visible.maxY - 260
            )
            newPanel.setFrameOrigin(origin)
        }

        applyWindowLevel(pinMode: store.config.widgetPinMode, on: newPanel)
        newPanel.orderFront(nil)
        self.panel = newPanel
    }

    private func hideWidget() {
        panel?.orderOut(nil)
    }

    private func applyWindowLevel(pinMode: WidgetPinMode, on target: NSPanel? = nil) {
        guard let win = target ?? panel else { return }
        switch pinMode {
        case .desktop:
            let desktopLevel = Int(CGWindowLevelForKey(.desktopIconWindow)) + 1
            win.level = NSWindow.Level(rawValue: desktopLevel)
            win.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        case .floating:
            win.level = .floating
            win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        }
    }

    func windowDidMove(_ notification: Notification) {
        guard let win = panel, let store else { return }
        let origin = win.frame.origin
        store.config.widgetOriginX = origin.x
        store.config.widgetOriginY = origin.y
    }
}
