from __future__ import annotations

from datetime import datetime, timezone
from PyQt6.QtCore import QPoint, Qt, QTimer
from PyQt6.QtGui import QGuiApplication
from PyQt6.QtWidgets import (
    QFrame,
    QHBoxLayout,
    QLabel,
    QPushButton,
    QScrollArea,
    QVBoxLayout,
    QWidget,
)

from zoneshift.models import (
    WidgetPinMode,
    WidgetSizeMode,
    day_phase,
    format_time,
    format_utc_offset,
    get_system_timezone_id,
    tz_entry,
)
from zoneshift.services.launcher_service import RuleRuntimeKind, ZoneShiftLinuxStore
from zoneshift.ui.analog_clock import AnalogClockWidget
from zoneshift.ui.styles import day_phase_emoji, load_app_pixmap


class DesktopWidgetWindow(QWidget):
    def __init__(self, store: ZoneShiftLinuxStore, open_main_cb) -> None:
        super().__init__()
        self._store = store
        self._open_main = open_main_cb
        self._drag_offset: QPoint | None = None

        self.setAttribute(Qt.WidgetAttribute.WA_TranslucentBackground, True)
        self.setWindowTitle("ZoneShift Widget")

        outer = QVBoxLayout(self)
        outer.setContentsMargins(10, 10, 10, 10)

        self.card = QFrame()
        self.card.setStyleSheet(
            "QFrame { background: rgba(15, 27, 49, 224); border: 1px solid rgba(255, 255, 255, 55); border-radius: 24px; }"
        )
        outer.addWidget(self.card)

        card_layout = QVBoxLayout(self.card)
        card_layout.setContentsMargins(14, 12, 14, 12)
        card_layout.setSpacing(8)

        # Header
        header = QHBoxLayout()
        header.setSpacing(8)
        self.sys_clock = AnalogClockWidget(get_system_timezone_id(), size=30, show_seconds=True)
        header.addWidget(self.sys_clock)

        t_col = QVBoxLayout()
        t_col.setSpacing(0)
        title_lbl = QLabel("ZoneShift")
        title_lbl.setStyleSheet("font-size: 12.5px; font-weight: 700; border: none; background: transparent;")
        self.sys_time_lbl = QLabel("")
        self.sys_time_lbl.setStyleSheet("font-size: 10.5px; color: #9fb0cc; border: none; background: transparent;")
        t_col.addWidget(title_lbl)
        t_col.addWidget(self.sys_time_lbl)
        header.addLayout(t_col)
        header.addStretch()

        self.pin_btn = QPushButton("🖥")
        self.pin_btn.setFixedSize(26, 24)
        self.pin_btn.setStyleSheet("padding: 0px; border-radius: 10px; font-size: 11px;")
        self.pin_btn.setToolTip("Toggle Pin to Desktop / Float on Top")
        self.pin_btn.clicked.connect(self._toggle_pin)
        header.addWidget(self.pin_btn)

        self.size_btn = QPushButton("⤡")
        self.size_btn.setFixedSize(26, 24)
        self.size_btn.setStyleSheet("padding: 0px; border-radius: 10px; font-size: 11px;")
        self.size_btn.setToolTip("Toggle Compact / Expanded")
        self.size_btn.clicked.connect(self._toggle_size)
        header.addWidget(self.size_btn)

        close_btn = QPushButton("✕")
        close_btn.setFixedSize(26, 24)
        close_btn.setStyleSheet("padding: 0px; border-radius: 10px; font-size: 10px;")
        close_btn.setToolTip("Hide Desktop Widget")
        close_btn.clicked.connect(self._hide_widget)
        header.addWidget(close_btn)
        card_layout.addLayout(header)

        sep = QFrame()
        sep.setFixedHeight(1)
        sep.setStyleSheet("background: rgba(255, 255, 255, 28); border: none;")
        card_layout.addWidget(sep)

        self.scroll = QScrollArea()
        self.scroll.setWidgetResizable(True)
        self.scroll.setMaximumHeight(280)
        self.scroll.setStyleSheet("border: none; background: transparent;")
        self.rules_host = QWidget()
        self.rules_host.setStyleSheet("border: none; background: transparent;")
        self.rules_layout = QVBoxLayout(self.rules_host)
        self.rules_layout.setContentsMargins(0, 0, 0, 0)
        self.rules_layout.setSpacing(6)
        self.scroll.setWidget(self.rules_host)
        card_layout.addWidget(self.scroll)

        # Expanded footer
        self.footer = QWidget()
        self.footer.setStyleSheet("border: none; background: transparent;")
        f_row = QHBoxLayout(self.footer)
        f_row.setContentsMargins(0, 2, 0, 0)
        f_row.setSpacing(6)

        self.auto_btn = QPushButton("○ Auto")
        self.auto_btn.setStyleSheet("padding: 4px 10px; font-size: 11px; border-radius: 11px;")
        self.auto_btn.clicked.connect(self._toggle_auto)
        f_row.addWidget(self.auto_btn)
        f_row.addStretch()

        self.reset_btn = QPushButton("↺ Reset All")
        self.reset_btn.setStyleSheet("padding: 4px 9px; font-size: 11px; border-radius: 11px;")
        self.reset_btn.clicked.connect(self._store.pause_and_restore_all)
        f_row.addWidget(self.reset_btn)

        open_btn = QPushButton("Open")
        open_btn.setStyleSheet("padding: 4px 10px; font-size: 11px; border-radius: 11px;")
        open_btn.clicked.connect(self._open_main)
        f_row.addWidget(open_btn)
        card_layout.addWidget(self.footer)

        self._restore_position()
        self.apply_mode()
        self.rebuild()

        self._store.subscribe(self.rebuild)
        self._timer = QTimer(self)
        self._timer.timeout.connect(self.rebuild)
        self._timer.start(1000)

    def _restore_position(self) -> None:
        if self._store.config.widget_x is not None and self._store.config.widget_y is not None:
            self.move(self._store.config.widget_x, self._store.config.widget_y)
            return
        screen = QGuiApplication.primaryScreen()
        if screen:
            geo = screen.availableGeometry()
            self.move(geo.right() - 350, geo.top() + 36)

    def apply_mode(self) -> None:
        compact = self._store.config.widget_size_mode == WidgetSizeMode.COMPACT.value
        floating = self._store.config.widget_pin_mode == WidgetPinMode.FLOATING.value

        self.setFixedWidth(272 if compact else 332)
        self.footer.setVisible(not compact)
        self.size_btn.setText("⤢" if compact else "⤡")
        self.pin_btn.setText("📌" if floating else "🖥")

        flags = Qt.WindowType.FramelessWindowHint | Qt.WindowType.Tool
        if floating:
            flags |= Qt.WindowType.WindowStaysOnTopHint
        else:
            flags |= Qt.WindowType.WindowStaysOnBottomHint

        was_visible = self.isVisible()
        self.setWindowFlags(flags)
        if was_visible:
            self.show()

    def rebuild(self) -> None:
        utc_now = datetime.now(timezone.utc)
        sys_tz = get_system_timezone_id()
        compact = self._store.config.widget_size_mode == WidgetSizeMode.COMPACT.value

        self.sys_clock.update_clock(utc_now, sys_tz, show_seconds=not compact)
        self.sys_time_lbl.setText(
            f"Ubuntu · {format_time(utc_now, sys_tz, self._store.config.use_24_hour_clock, include_seconds=not compact)}"
        )

        self.auto_btn.setText("● Auto" if self._store.config.global_auto_watch else "○ Auto")
        self.reset_btn.setVisible(self._store.active_shifted_count > 0 or self._store.has_any_enabled_rule)

        while self.rules_layout.count():
            item = self.rules_layout.takeAt(0)
            if item.widget():
                item.widget().deleteLater()

        if not self._store.config.rules:
            empty = QLabel("No apps configured yet.\nClick Open to add apps.")
            empty.setAlignment(Qt.AlignmentFlag.AlignCenter)
            empty.setStyleSheet("font-size: 11.5px; color: #9fb0cc; padding: 12px; border: none; background: transparent;")
            self.rules_layout.addWidget(empty)
            self.adjustSize()
            return

        for rule in self._store.config.rules:
            state = self._store.state_for(rule)
            eff_tz = rule.time_zone_id if rule.is_enabled else sys_tz

            row_frame = QFrame()
            row_frame.setStyleSheet(
                "QFrame { background: rgba(255, 255, 255, 22); border: 1px solid rgba(255, 255, 255, 26); border-radius: 13px; }"
            )
            row = QHBoxLayout(row_frame)
            row.setContentsMargins(9, 6, 9, 6)
            row.setSpacing(8)

            icon_lbl = QLabel()
            icon_lbl.setPixmap(load_app_pixmap(rule.icon_path, rule.app_name, 22 if compact else 26))
            icon_lbl.setStyleSheet("border: none; background: transparent;")
            row.addWidget(icon_lbl)

            left = QVBoxLayout()
            left.setSpacing(0)
            name_lbl = QLabel(rule.app_name)
            name_lbl.setStyleSheet("font-size: 12px; font-weight: 600; border: none; background: transparent;")
            left.addWidget(name_lbl)
            if not compact:
                emoji = day_phase_emoji(day_phase(utc_now, eff_tz))
                sub = QLabel(f"{emoji} {tz_entry(rule.time_zone_id).city} · {format_utc_offset(utc_now, rule.time_zone_id)}")
                sub.setStyleSheet("font-size: 10px; color: #9fb0cc; border: none; background: transparent;")
                left.addWidget(sub)
            row.addLayout(left, 1)

            tm_lbl = QLabel(format_time(utc_now, eff_tz, self._store.config.use_24_hour_clock, include_seconds=not compact))
            tm_lbl.setStyleSheet("font-size: 13px; font-weight: 700; border: none; background: transparent;")
            row.addWidget(tm_lbl)

            is_shifted = state.kind == RuleRuntimeKind.RUNNING_SHIFTED
            act = QPushButton("↺" if is_shifted else ("↻" if state.is_running else "▶"))
            act.setObjectName("" if is_shifted else "ProminentBtn")
            act.setFixedSize(26, 24)
            act.setStyleSheet("padding: 0px; border-radius: 10px; font-size: 11px;")
            act.setEnabled(rule.is_enabled or is_shifted)
            if is_shifted:
                act.clicked.connect(lambda _=False, r=rule: self._store.restore_to_system_time(r, disable_rule=True))
            else:
                act.clicked.connect(lambda _=False, r=rule: self._store.launch_or_relaunch(r))
            row.addWidget(act)

            self.rules_layout.addWidget(row_frame)

        self.adjustSize()

    def mousePressEvent(self, event) -> None:
        if event.button() == Qt.MouseButton.LeftButton:
            # Prefer native compositor move (works seamlessly on Wayland & X11)
            handle = self.windowHandle()
            if handle and handle.startSystemMove():
                event.accept()
                return
            self._drag_offset = event.globalPosition().toPoint() - self.frameGeometry().topLeft()
            event.accept()

    def mouseMoveEvent(self, event) -> None:
        if self._drag_offset is not None and event.buttons() & Qt.MouseButton.LeftButton:
            self.move(event.globalPosition().toPoint() - self._drag_offset)
            event.accept()

    def mouseReleaseEvent(self, event) -> None:
        self._drag_offset = None
        pos = self.pos()
        self._store.config.widget_x = pos.x()
        self._store.config.widget_y = pos.y()
        self._store.save(notify_widget=False)

    def _toggle_pin(self) -> None:
        self._store.config.widget_pin_mode = (
            WidgetPinMode.FLOATING.value
            if self._store.config.widget_pin_mode == WidgetPinMode.DESKTOP.value
            else WidgetPinMode.DESKTOP.value
        )
        self._store.save(notify_widget=True)

    def _toggle_size(self) -> None:
        self._store.config.widget_size_mode = (
            WidgetSizeMode.EXPANDED.value
            if self._store.config.widget_size_mode == WidgetSizeMode.COMPACT.value
            else WidgetSizeMode.COMPACT.value
        )
        self._store.save(notify_widget=True)

    def _toggle_auto(self) -> None:
        self._store.config.global_auto_watch = not self._store.config.global_auto_watch
        self._store.save(notify_widget=True)

    def _hide_widget(self) -> None:
        self._store.config.show_desktop_widget = False
        self._store.save(notify_widget=True)
