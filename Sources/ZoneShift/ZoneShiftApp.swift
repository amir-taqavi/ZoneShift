import AppKit
import SwiftUI

@MainActor
final class AppCoordinator: ObservableObject {
    let store: ZoneShiftStore
    private var widgetController: DesktopWidgetController?
    private var openMainWindowAction: (() -> Void)?

    init() {
        self.store = ZoneShiftStore()
    }

    func bind(openMainWindow: @escaping () -> Void) {
        self.openMainWindowAction = openMainWindow
        if widgetController == nil {
            let controller = DesktopWidgetController(store: store) {
                openMainWindow()
            }
            self.widgetController = controller
            store.onWidgetConfigChanged = { [weak controller] in
                controller?.syncWithConfig()
            }
            controller.syncWithConfig()
        }
    }

    func openMain() {
        openMainWindowAction?()
    }
}

final class ZoneShiftAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep running in Menu Bar / Desktop Widget when main window is closed
        false
    }
}

@main
struct ZoneShiftApp: App {
    @NSApplicationDelegateAdaptor(ZoneShiftAppDelegate.self) private var appDelegate
    @StateObject private var coordinator = AppCoordinator()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("ZoneShift", id: "main") {
            MainWindowView(store: coordinator.store)
                .onAppear {
                    coordinator.bind {
                        openWindow(id: "main")
                        NSApp.activate(ignoringOtherApps: true)
                    }
                }
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified(showsTitle: true))
        .windowResizability(.contentMinSize)
        .defaultSize(width: 860, height: 600)

        MenuBarExtra {
            MenuBarPopoverView(store: coordinator.store) {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            }
            .onAppear {
                coordinator.bind {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: coordinator.store.activeShiftedCount > 0 ? "clock.badge.checkmark.fill" : "clock.badge.checkmark")
                if coordinator.store.activeShiftedCount > 0 {
                    Text("\(coordinator.store.activeShiftedCount)")
                        .font(.caption2.monospacedDigit())
                }
            }
        }
        .menuBarExtraStyle(.window)
    }
}
