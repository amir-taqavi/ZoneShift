from __future__ import annotations

from datetime import datetime, timezone
from pathlib import Path
from PyQt6.QtCore import Qt
from PyQt6.QtWidgets import (
    QDialog,
    QFileDialog,
    QFrame,
    QHBoxLayout,
    QLabel,
    QLineEdit,
    QPushButton,
    QScrollArea,
    QVBoxLayout,
    QWidget,
)

from zoneshift.models import InstalledApp, format_utc_offset, tz_entry
from zoneshift.services.launcher_service import ZoneShiftLinuxStore
from zoneshift.ui.styles import load_app_pixmap
from zoneshift.ui.tz_picker_dialog import TimeZonePickerDialog

QUICK_CHIPS: list[tuple[str, str]] = [
    ("America/New_York", "US East"),
    ("America/Los_Angeles", "US West"),
    ("Europe/London", "London"),
    ("Europe/Berlin", "Europe"),
    ("Asia/Dubai", "Dubai"),
    ("Asia/Tehran", "Tehran"),
    ("Asia/Tokyo", "Tokyo"),
    ("UTC", "UTC"),
]


class AppPickerDialog(QDialog):
    def __init__(self, store: ZoneShiftLinuxStore, parent=None) -> None:
        super().__init__(parent)
        self.setWindowTitle("Add Application")
        self.resize(560, 590)
        self._store = store
        self._selected_app: InstalledApp | None = None
        self._selected_tz: str = "America/New_York"

        root = QVBoxLayout(self)
        root.setContentsMargins(18, 16, 18, 16)
        root.setSpacing(12)

        header = QHBoxLayout()
        t_col = QVBoxLayout()
        t_col.setSpacing(2)
        h_lbl = QLabel("Add Application")
        h_lbl.setStyleSheet("font-size: 17px; font-weight: 700;")
        s_lbl = QLabel("Choose any installed Ubuntu app (APT, Snap, Flatpak) or browse an AppImage/binary.")
        s_lbl.setStyleSheet("font-size: 11.5px; color: #9fb0cc;")
        t_col.addWidget(h_lbl)
        t_col.addWidget(s_lbl)
        header.addLayout(t_col)
        header.addStretch()

        browse_btn = QPushButton("Browse Binary...")
        browse_btn.clicked.connect(self._browse_binary)
        header.addWidget(browse_btn)

        cancel_btn = QPushButton("Cancel")
        cancel_btn.clicked.connect(self.reject)
        header.addWidget(cancel_btn)
        root.addLayout(header)

        self.search = QLineEdit()
        self.search.setObjectName("GlassSearch")
        self.search.setPlaceholderText("Search Telegram, Chrome, Firefox, Blender, VS Code, Slack...")
        self.search.textChanged.connect(self._populate_apps)
        root.addWidget(self.search)

        self.scroll = QScrollArea()
        self.scroll.setWidgetResizable(True)
        self.container = QWidget()
        self.apps_layout = QVBoxLayout(self.container)
        self.apps_layout.setContentsMargins(0, 0, 4, 4)
        self.apps_layout.setSpacing(7)
        self.scroll.setWidget(self.container)
        root.addWidget(self.scroll, 1)

        # Bottom dock card
        dock = QFrame()
        dock.setObjectName("GlassCard")
        dock_layout = QVBoxLayout(dock)
        dock_layout.setContentsMargins(14, 12, 14, 12)
        dock_layout.setSpacing(10)

        top_dock = QHBoxLayout()
        self.tz_btn = QPushButton()
        self.tz_btn.setObjectName("TzPillBtn")
        self.tz_btn.clicked.connect(self._open_tz_picker)
        top_dock.addWidget(self.tz_btn)
        top_dock.addStretch()

        self.add_btn = QPushButton("Add App")
        self.add_btn.setObjectName("ProminentBtn")
        self.add_btn.setEnabled(False)
        self.add_btn.clicked.connect(self._confirm_add)
        top_dock.addWidget(self.add_btn)
        dock_layout.addLayout(top_dock)

        self.chips_row = QHBoxLayout()
        self.chips_row.setSpacing(6)
        dock_layout.addLayout(self.chips_row)
        root.addWidget(dock)

        self._refresh_tz_controls()
        self._populate_apps("")

    def _refresh_tz_controls(self) -> None:
        entry = tz_entry(self._selected_tz)
        off = format_utc_offset(datetime.now(timezone.utc), self._selected_tz)
        self.tz_btn.setText(f"🌐  {entry.display_label} ({off})  ▾")

        while self.chips_row.count():
            item = self.chips_row.takeAt(0)
            if item.widget():
                item.widget().deleteLater()

        for tz_id, label in QUICK_CHIPS:
            active = tz_id == self._selected_tz
            chip = QPushButton(label)
            chip.setCursor(Qt.CursorShape.PointingHandCursor)
            bg = "rgba(10, 132, 255, 0.34)" if active else "rgba(255, 255, 255, 0.09)"
            border = "rgba(10, 132, 255, 0.65)" if active else "rgba(255, 255, 255, 0.14)"
            chip.setStyleSheet(
                f"QPushButton {{ background: {bg}; border: 1px solid {border}; border-radius: 10px; padding: 4px 8px; font-size: 11px; }}"
            )
            chip.clicked.connect(lambda _=False, z=tz_id: self._select_tz(z))
            self.chips_row.addWidget(chip)

    def _select_tz(self, tz_id: str) -> None:
        self._selected_tz = tz_id
        self._refresh_tz_controls()

    def _open_tz_picker(self) -> None:
        dlg = TimeZonePickerDialog("Select Time Zone", self._selected_tz, self._store.config.use_24_hour_clock, self)
        if dlg.exec() == QDialog.DialogCode.Accepted and dlg.selected_tz_id:
            self._selected_tz = dlg.selected_tz_id
            self._refresh_tz_controls()

    def _populate_apps(self, query: str) -> None:
        while self.apps_layout.count():
            item = self.apps_layout.takeAt(0)
            if item.widget():
                item.widget().deleteLater()

        q = query.strip().lower()
        apps = [
            a for a in self._store.installed_apps
            if not q or q in a.name.lower() or q in a.exec_cmd.lower() or q in a.source.lower()
        ]

        for app in apps[:150]:
            selected = self._selected_app is not None and self._selected_app.desktop_id == app.desktop_id and self._selected_app.exec_cmd == app.exec_cmd
            btn = QPushButton()
            btn.setCursor(Qt.CursorShape.PointingHandCursor)
            bg = "rgba(10, 132, 255, 0.28)" if selected else "rgba(255, 255, 255, 0.08)"
            border = "rgba(10, 132, 255, 0.65)" if selected else "rgba(255, 255, 255, 0.13)"
            btn.setStyleSheet(
                f"QPushButton {{ background: {bg}; border: 1px solid {border}; border-radius: 14px; text-align: left; padding: 8px 12px; }}"
                "QPushButton:hover { background: rgba(255, 255, 255, 0.14); }"
            )

            row = QHBoxLayout(btn)
            row.setContentsMargins(0, 0, 0, 0)
            row.setSpacing(10)

            icon_lbl = QLabel()
            icon_lbl.setPixmap(load_app_pixmap(app.icon_path, app.name, 30))
            icon_lbl.setFixedSize(30, 30)
            icon_lbl.setStyleSheet("background: transparent;")
            row.addWidget(icon_lbl)

            text_col = QVBoxLayout()
            text_col.setSpacing(1)
            name_lbl = QLabel(f"{app.name}  ({app.source})")
            name_lbl.setStyleSheet("font-size: 13px; font-weight: 600; background: transparent;")
            cmd_lbl = QLabel(app.exec_cmd)
            cmd_lbl.setStyleSheet("font-size: 10.5px; color: #9fb0cc; background: transparent;")
            text_col.addWidget(name_lbl)
            text_col.addWidget(cmd_lbl)
            row.addLayout(text_col, 1)

            if selected:
                chk = QLabel("✓")
                chk.setStyleSheet("font-size: 16px; font-weight: 700; color: #38bdf8; background: transparent;")
                row.addWidget(chk)

            btn.setMinimumHeight(52)
            btn.clicked.connect(lambda _=False, a=app: self._pick_app(a))
            self.apps_layout.addWidget(btn)

        self.apps_layout.addStretch()

    def _pick_app(self, app: InstalledApp) -> None:
        self._selected_app = app
        self.add_btn.setEnabled(True)
        self._populate_apps(self.search.text())

    def _browse_binary(self) -> None:
        path, _ = QFileDialog.getOpenFileName(self, "Choose Executable or AppImage", str(Path.home()))
        if not path:
            return
        p = Path(path)
        app = InstalledApp(
            name=p.stem,
            exec_cmd=f'"{path}"',
            desktop_id=p.stem.lower(),
            source="Custom",
        )
        self._store.installed_apps.insert(0, app)
        self._pick_app(app)

    def _confirm_add(self) -> None:
        if not self._selected_app:
            return
        self._store.add_rule(self._selected_app, self._selected_tz)
        self.accept()
