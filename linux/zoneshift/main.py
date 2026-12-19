from __future__ import annotations

import sys
from PyQt6.QtGui import QAction
from PyQt6.QtWidgets import QApplication, QMenu, QSystemTrayIcon

from zoneshift.services.launcher_service import ZoneShiftLinuxStore
from zoneshift.ui.desktop_widget import DesktopWidgetWindow
from zoneshift.ui.main_window import MainWindow
from zoneshift.ui.styles import APP_STYLESHEET, create_zoneshift_icon
from zoneshift.ui.tray_popover import TrayPopoverWindow


def main() -> int:
    app = QApplication(sys.argv)
    app.setApplicationName("ZoneShift")
    app.setDesktopFileName("zoneshift")
    app.setQuitOnLastWindowClosed(False)
    app.setStyleSheet(APP_STYLESHEET)

    icon = create_zoneshift_icon(64)
    app.setWindowIcon(icon)

    store = ZoneShiftLinuxStore()
    main_win = MainWindow(store)
    widget_win = DesktopWidgetWindow(store, main_win.show)

    def open_main() -> None:
        main_win.show()
        main_win.raise_()
        main_win.activateWindow()

    def quit_app() -> None:
        if tray:
            tray.hide()
        app.quit()

    tray_popover = TrayPopoverWindow(store, open_main, quit_app)

    def sync_widget() -> None:
        widget_win.apply_mode()
        if store.config.show_desktop_widget:
            widget_win.show()
        else:
            widget_win.hide()

    store.subscribe_widget(sync_widget)

    tray: QSystemTrayIcon | None = None
    if QSystemTrayIcon.isSystemTrayAvailable():
        tray = QSystemTrayIcon(icon, app)
        tray.setToolTip("ZoneShift — Per-App Time Zones")

        menu = QMenu()
        a_open = QAction("Open ZoneShift", menu)
        a_open.triggered.connect(open_main)
        a_widget = QAction("Toggle Desktop Widget", menu)
        a_widget.triggered.connect(lambda: _toggle_widget(store))
        a_reset = QAction("Pause All & Restore Ubuntu Time", menu)
        a_reset.triggered.connect(store.pause_and_restore_all)
        a_quit = QAction("Quit ZoneShift", menu)
        a_quit.triggered.connect(quit_app)

        menu.addAction(a_open)
        menu.addAction(a_widget)
        menu.addSeparator()
        menu.addAction(a_reset)
        menu.addSeparator()
        menu.addAction(a_quit)
        tray.setContextMenu(menu)

        def on_tray_activated(reason: QSystemTrayIcon.ActivationReason) -> None:
            if reason == QSystemTrayIcon.ActivationReason.Trigger:
                if tray_popover.isVisible():
                    tray_popover.hide()
                else:
                    tray_popover.show_near_cursor()
            elif reason == QSystemTrayIcon.ActivationReason.DoubleClick:
                open_main()

        tray.activated.connect(on_tray_activated)
        tray.show()

    main_win.show()
    sync_widget()
    return app.exec()


def _toggle_widget(store: ZoneShiftLinuxStore) -> None:
    store.config.show_desktop_widget = not store.config.show_desktop_widget
    store.save(notify_widget=True)


if __name__ == "__main__":
    raise SystemExit(main())
