from __future__ import annotations

from datetime import datetime, timezone
from PyQt6.QtCore import Qt, QTimer
from PyQt6.QtGui import QCursor, QGuiApplication
from PyQt6.QtWidgets import (
    QFrame,
    QHBoxLayout,
    QLabel,
    QMessageBox,
    QPushButton,
    QScrollArea,
    QVBoxLayout,
    QWidget,
)

from zoneshift.models import format_time, get_system_timezone_id, tz_entry
from zoneshift.services.launcher_service import RuleRuntimeKind, ZoneShiftLinuxStore
from zoneshift.ui.analog_clock import AnalogClockWidget
from zoneshift.ui.styles import load_app_pixmap


class TrayPopoverWindow(QWidget):
    def __init__(self, store: ZoneShiftLinuxStore, open_main_cb, quit_cb) -> None:
        super().__init__()
        self._store = store
        self._open_main = open_main_cb
        self._quit = quit_cb

        self.setWindowFlags(Qt.WindowType.Popup | Qt.WindowType.FramelessWindowHint)
        self.setAttribute(Qt.WidgetAttribute.WA_TranslucentBackground, True)
        self.setFixedWidth(366)

        outer = QVBoxLayout(self)
        outer.setContentsMargins(10, 10, 10, 10)

        card = QFrame()
        card.setStyleSheet(
            "QFrame { background: rgba(15, 27, 49, 240); border: 1px solid rgba(255, 255, 255, 58); border-radius: 22px; }"
        )
        outer.addWidget(card)

        layout = QVBoxLayout(card)
        layout.setContentsMargins(14, 14, 14, 14)
        layout.setSpacing(10)

        # Header
        hero = QFrame()
        hero.setStyleSheet("QFrame { background: rgba(255,255,255,24); border: 1px solid rgba(255,255,255,34); border-radius: 16px; }")
        h_row = QHBoxLayout(hero)
        h_row.setContentsMargins(12, 10, 12, 10)
        self.analog = AnalogClockWidget(get_system_timezone_id(), size=34)
        h_row.addWidget(self.analog)
        t_col = QVBoxLayout()
        t_col.setSpacing(0)
        lbl = QLabel("ZoneShift")
        lbl.setStyleSheet("font-size: 14px; font-weight: 700; border: none; background: transparent;")
        self.sys_city = QLabel("")
        self.sys_city.setStyleSheet("font-size: 10.5px; color: #9fb0cc; border: none; background: transparent;")
        t_col.addWidget(lbl)
        t_col.addWidget(self.sys_city)
        h_row.addLayout(t_col)
        h_row.addStretch()
        self.sys_time = QLabel("")
        self.sys_time.setStyleSheet("font-size: 17px; font-weight: 700; border: none; background: transparent;")
        h_row.addWidget(self.sys_time)
        layout.addWidget(hero)

        # Control Center tiles
        tiles = QHBoxLayout()
        tiles.setSpacing(8)
        self.auto_tile = QPushButton()
        self.auto_tile.clicked.connect(self._toggle_auto)
        self.widget_tile = QPushButton()
        self.widget_tile.clicked.connect(self._toggle_widget)
        tiles.addWidget(self.auto_tile)
        tiles.addWidget(self.widget_tile)
        layout.addLayout(tiles)

        # Rules list
        self.scroll = QScrollArea()
        self.scroll.setWidgetResizable(True)
        self.scroll.setMaximumHeight(240)
        self.scroll.setStyleSheet("border: none; background: transparent;")
        self.host = QWidget()
        self.host.setStyleSheet("border: none; background: transparent;")
        self.rules_layout = QVBoxLayout(self.host)
        self.rules_layout.setContentsMargins(0, 0, 0, 0)
        self.rules_layout.setSpacing(6)
        self.scroll.setWidget(self.host)
        layout.addWidget(self.scroll)

        self.reset_btn = QPushButton("↺  Pause All & Restore Ubuntu Time")
        self.reset_btn.setStyleSheet(
            "QPushButton { background: rgba(234, 88, 12, 0.28); border: 1px solid rgba(251, 146, 60, 0.45); border-radius: 12px; padding: 8px; }"
        )
        self.reset_btn.clicked.connect(self._store.pause_and_restore_all)
        layout.addWidget(self.reset_btn)

        # Footer
        footer = QHBoxLayout()
        open_btn = QPushButton("Open App")
        open_btn.setObjectName("ProminentBtn")
        open_btn.clicked.connect(self._open_and_close)
        footer.addWidget(open_btn)
        footer.addStretch()

        self.zero_btn = QPushButton("Zero Out")
        self.zero_btn.setStyleSheet("color: #f87171;")
        self.zero_btn.clicked.connect(self._zero_out)
        footer.addWidget(self.zero_btn)

        quit_btn = QPushButton("Quit")
        quit_btn.clicked.connect(self._quit)
        footer.addWidget(quit_btn)
        layout.addLayout(footer)

        self._timer = QTimer(self)
        self._timer.timeout.connect(self._tick)
        self._timer.start(1000)

    def show_near_cursor(self) -> None:
        self.rebuild()
        self.adjustSize()
        pos = QCursor.pos()
        screen = QGuiApplication.screenAt(pos) or QGuiApplication.primaryScreen()
        if screen:
            geo = screen.availableGeometry()
            x = min(max(pos.x() - self.width() // 2, geo.left() + 8), geo.right() - self.width() - 8)
            y = geo.top() + 8 if pos.y() < geo.center().y() else geo.bottom() - self.height() - 8
            self.move(x, y)
        self.show()
        self.activateWindow()

    def _tick(self) -> None:
        if self.isVisible():
            self.rebuild()

    def rebuild(self) -> None:
        utc_now = datetime.now(timezone.utc)
        sys_tz = get_system_timezone_id()
        self.analog.update_clock(utc_now, sys_tz)
        self.sys_city.setText(f"Ubuntu · {tz_entry(sys_tz).city}")
        self.sys_time.setText(format_time(utc_now, sys_tz, self._store.config.use_24_hour_clock, include_seconds=True))

        auto_on = self._store.config.global_auto_watch
        self.auto_tile.setText("● Auto-Watch: ON" if auto_on else "○ Auto-Watch: OFF")
        self.auto_tile.setStyleSheet(
            f"background: {'rgba(99, 102, 241, 0.36)' if auto_on else 'rgba(255,255,255,0.10)'}; border-radius: 13px; padding: 9px;"
        )

        w_on = self._store.config.show_desktop_widget
        self.widget_tile.setText("● Widget: Visible" if w_on else "○ Widget: Hidden")
        self.widget_tile.setStyleSheet(
            f"background: {'rgba(10, 132, 255, 0.36)' if w_on else 'rgba(255,255,255,0.10)'}; border-radius: 13px; padding: 9px;"
        )

        self.reset_btn.setVisible(self._store.active_shifted_count > 0 or self._store.has_any_enabled_rule)
        self.zero_btn.setVisible(bool(self._store.config.rules))

        while self.rules_layout.count():
            item = self.rules_layout.takeAt(0)
            if item.widget():
                item.widget().deleteLater()

        if not self._store.config.rules:
            lbl = QLabel("No apps configured yet.")
            lbl.setAlignment(Qt.AlignmentFlag.AlignCenter)
            lbl.setStyleSheet("color: #9fb0cc; padding: 14px; border: none; background: transparent;")
            self.rules_layout.addWidget(lbl)
            return

        for rule in self._store.config.rules:
            state = self._store.state_for(rule)
            eff_tz = rule.time_zone_id if rule.is_enabled else sys_tz

            row_frame = QFrame()
            row_frame.setStyleSheet("QFrame { background: rgba(255,255,255,22); border-radius: 13px; border: none; }")
            row = QHBoxLayout(row_frame)
            row.setContentsMargins(10, 7, 10, 7)
            row.setSpacing(8)

            ic = QLabel()
            ic.setPixmap(load_app_pixmap(rule.icon_path, rule.app_name, 26))
            row.addWidget(ic)

            col = QVBoxLayout()
            col.setSpacing(0)
            n = QLabel(rule.app_name)
            n.setStyleSheet("font-size: 12.5px; font-weight: 600; background: transparent;")
            c = QLabel(tz_entry(rule.time_zone_id).city)
            c.setStyleSheet("font-size: 10.5px; color: #9fb0cc; background: transparent;")
            col.addWidget(n)
            col.addWidget(c)
            row.addLayout(col, 1)

            tm = QLabel(format_time(utc_now, eff_tz, self._store.config.use_24_hour_clock, include_seconds=False))
            tm.setStyleSheet("font-size: 13.5px; font-weight: 700; background: transparent;")
            row.addWidget(tm)

            is_shifted = state.kind == RuleRuntimeKind.RUNNING_SHIFTED
            btn = QPushButton("↺" if is_shifted else ("↻" if state.is_running else "▶"))
            btn.setObjectName("" if is_shifted else "ProminentBtn")
            btn.setFixedSize(28, 24)
            btn.setStyleSheet("padding: 0px; border-radius: 10px;")
            if is_shifted:
                btn.clicked.connect(lambda _=False, r=rule: self._store.restore_to_system_time(r, disable_rule=True))
            else:
                btn.clicked.connect(lambda _=False, r=rule: self._store.launch_or_relaunch(r))
            row.addWidget(btn)
            self.rules_layout.addWidget(row_frame)

    def _toggle_auto(self) -> None:
        self._store.config.global_auto_watch = not self._store.config.global_auto_watch
        self._store.save(notify_widget=True)
        self.rebuild()

    def _toggle_widget(self) -> None:
        self._store.config.show_desktop_widget = not self._store.config.show_desktop_widget
        self._store.save(notify_widget=True)
        self.rebuild()

    def _open_and_close(self) -> None:
        self.hide()
        self._open_main()

    def _zero_out(self) -> None:
        self.hide()
        ans = QMessageBox.warning(
            None,
            "Zero Out Everything?",
            "Restore all shifted running apps to Ubuntu system time and remove all saved rules?",
            QMessageBox.StandardButton.Yes | QMessageBox.StandardButton.Cancel,
        )
        if ans == QMessageBox.StandardButton.Yes:
            self._store.reset_everything_to_factory()
