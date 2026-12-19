from __future__ import annotations

import subprocess
from PyQt6.QtWidgets import (
    QDialog,
    QFrame,
    QHBoxLayout,
    QLabel,
    QMessageBox,
    QPushButton,
    QScrollArea,
    QVBoxLayout,
    QWidget,
)

from zoneshift.models import WidgetPinMode, WidgetSizeMode
from zoneshift.services.autostart_service import is_autostart_enabled, set_autostart_enabled
from zoneshift.services.config_store import get_config_dir
from zoneshift.services.launcher_service import ZoneShiftLinuxStore, run_tz_self_test
from zoneshift.ui.styles import GlassSwitch


class SettingsDialog(QDialog):
    def __init__(self, store: ZoneShiftLinuxStore, parent=None) -> None:
        super().__init__(parent)
        self.setWindowTitle("Settings & Diagnostics")
        self.resize(560, 620)
        self._store = store

        root = QVBoxLayout(self)
        root.setContentsMargins(18, 16, 18, 16)
        root.setSpacing(12)

        header = QHBoxLayout()
        h_lbl = QLabel("Settings & Diagnostics")
        h_lbl.setStyleSheet("font-size: 17px; font-weight: 700;")
        header.addWidget(h_lbl)
        header.addStretch()
        done_btn = QPushButton("Done")
        done_btn.setObjectName("ProminentBtn")
        done_btn.clicked.connect(self.accept)
        header.addWidget(done_btn)
        root.addLayout(header)

        scroll = QScrollArea()
        scroll.setWidgetResizable(True)
        body = QWidget()
        col = QVBoxLayout(body)
        col.setContentsMargins(0, 0, 4, 8)
        col.setSpacing(12)

        # General card
        gen_card = self._make_card("GENERAL")
        gl = gen_card.layout()
        self.auto_sw = GlassSwitch(self._store.config.global_auto_watch)
        self.auto_sw.clicked.connect(self._toggle_auto)
        gl.addLayout(self._toggle_row("Auto-Watch Mode (relaunch configured apps when opened normally)", self.auto_sw))

        self.h24_sw = GlassSwitch(self._store.config.use_24_hour_clock)
        self.h24_sw.clicked.connect(self._toggle_24h)
        gl.addLayout(self._toggle_row("Use 24-Hour Clock Display", self.h24_sw))

        self.login_sw = GlassSwitch(is_autostart_enabled())
        self.login_sw.clicked.connect(self._toggle_autostart)
        gl.addLayout(self._toggle_row("Launch ZoneShift at Ubuntu Login (~/.config/autostart)", self.login_sw))
        col.addWidget(gen_card)

        # Widget card
        w_card = self._make_card("DESKTOP WIDGET")
        wl = w_card.layout()
        self.widget_sw = GlassSwitch(self._store.config.show_desktop_widget)
        self.widget_sw.clicked.connect(self._toggle_widget)
        wl.addLayout(self._toggle_row("Show Desktop Glass Widget", self.widget_sw))

        w_btns = QHBoxLayout()
        pin_d = QPushButton("Pin to Desktop")
        pin_d.clicked.connect(lambda: self._set_pin(WidgetPinMode.DESKTOP.value))
        pin_f = QPushButton("Float on Top")
        pin_f.clicked.connect(lambda: self._set_pin(WidgetPinMode.FLOATING.value))
        sz_c = QPushButton("Compact")
        sz_c.clicked.connect(lambda: self._set_size(WidgetSizeMode.COMPACT.value))
        sz_e = QPushButton("Expanded")
        sz_e.clicked.connect(lambda: self._set_size(WidgetSizeMode.EXPANDED.value))
        for b in (pin_d, pin_f, sz_c, sz_e):
            w_btns.addWidget(b)
        wl.addLayout(w_btns)
        col.addWidget(w_card)

        # Live Verification Self-Test
        test_card = self._make_card("LIVE TZ ISOLATION VERIFICATION")
        tl = test_card.layout()
        t_row = QHBoxLayout()
        t_info = QLabel("Compare Ubuntu system clock vs isolated process with TZ=America/New_York:")
        t_info.setStyleSheet("font-size: 12px; color: #9fb0cc;")
        t_info.setWordWrap(True)
        run_btn = QPushButton("Run Live Test")
        run_btn.setObjectName("ProminentBtn")
        run_btn.clicked.connect(self._run_test)
        t_row.addWidget(t_info, 1)
        t_row.addWidget(run_btn)
        tl.addLayout(t_row)

        self.test_out = QLabel("")
        self.test_out.setStyleSheet(
            "font-family: monospace; font-size: 11.5px; color: #4ade80; background: rgba(0,0,0,0.28); padding: 8px 10px; border-radius: 10px;"
        )
        self.test_out.setVisible(False)
        self.test_out.setWordWrap(True)
        tl.addWidget(self.test_out)
        col.addWidget(test_card)

        # Reset & Restore
        rst_card = self._make_card("RESET & RESTORE")
        rl = rst_card.layout()
        r_row = QHBoxLayout()
        pause_btn = QPushButton("Pause All & Restore Running Apps")
        pause_btn.clicked.connect(self._pause_all)
        zero_btn = QPushButton("Zero Out Everything")
        zero_btn.setObjectName("DangerBtn")
        zero_btn.clicked.connect(self._zero_out)
        r_row.addWidget(pause_btn)
        r_row.addWidget(zero_btn)
        rl.addLayout(r_row)

        cfg_btn = QPushButton(f"Open Config Folder ({get_config_dir()})")
        cfg_btn.clicked.connect(self._open_config_dir)
        rl.addWidget(cfg_btn)
        col.addWidget(rst_card)

        # Notes
        notes = QFrame()
        notes.setObjectName("GlassCard")
        nl = QVBoxLayout(notes)
        nl.setContentsMargins(14, 12, 14, 12)
        n_lbl = QLabel(
            "• Your Ubuntu system clock (/etc/localtime) is never modified and no sudo is required.\n"
            "• Works natively for APT, Snap, AppImage, Chromium/Chrome, Firefox, Electron, Qt (Telegram), and GTK apps via per-process TZ.\n"
            "• Flatpak apps automatically receive --env=TZ=<zone> so the sandbox inherits your chosen time zone.\n"
            "• Status detection inspects /proc/<pid>/environ directly so shifted apps stay recognized even if ZoneShift restarts."
        )
        n_lbl.setWordWrap(True)
        n_lbl.setStyleSheet("font-size: 11.5px; color: #9fb0cc;")
        nl.addWidget(n_lbl)
        col.addWidget(notes)

        col.addStretch()
        scroll.setWidget(body)
        root.addWidget(scroll)

    def _make_card(self, title: str) -> QFrame:
        card = QFrame()
        card.setObjectName("GlassCard")
        lay = QVBoxLayout(card)
        lay.setContentsMargins(14, 12, 14, 12)
        lay.setSpacing(10)
        hdr = QLabel(title)
        hdr.setStyleSheet("font-size: 10.5px; font-weight: 700; color: #8fa3c4;")
        lay.addWidget(hdr)
        return card

    def _toggle_row(self, text: str, switch: GlassSwitch) -> QHBoxLayout:
        row = QHBoxLayout()
        lbl = QLabel(text)
        lbl.setStyleSheet("font-size: 12.5px;")
        row.addWidget(lbl, 1)
        row.addWidget(switch)
        return row

    def _toggle_auto(self) -> None:
        self._store.config.global_auto_watch = self.auto_sw.isChecked()
        self._store.save(notify_widget=True)

    def _toggle_24h(self) -> None:
        self._store.config.use_24_hour_clock = self.h24_sw.isChecked()
        self._store.save(notify_widget=True)

    def _toggle_autostart(self) -> None:
        set_autostart_enabled(self.login_sw.isChecked())
        self.login_sw.setChecked(is_autostart_enabled())

    def _toggle_widget(self) -> None:
        self._store.config.show_desktop_widget = self.widget_sw.isChecked()
        self._store.save(notify_widget=True)

    def _set_pin(self, mode: str) -> None:
        self._store.config.widget_pin_mode = mode
        self._store.save(notify_widget=True)

    def _set_size(self, mode: str) -> None:
        self._store.config.widget_size_mode = mode
        self._store.save(notify_widget=True)

    def _run_test(self) -> None:
        sys_out, shifted_out = run_tz_self_test("America/New_York")
        self.test_out.setText(f"Ubuntu System:   {sys_out}\nShifted Process: {shifted_out}")
        self.test_out.setVisible(True)

    def _pause_all(self) -> None:
        self._store.pause_and_restore_all()
        self.auto_sw.setChecked(self._store.config.global_auto_watch)

    def _zero_out(self) -> None:
        ans = QMessageBox.warning(
            self,
            "Zero Out Everything?",
            "This disables Auto-Watch, restores any shifted running apps back to Ubuntu system time, and removes all saved rules.",
            QMessageBox.StandardButton.Yes | QMessageBox.StandardButton.Cancel,
        )
        if ans == QMessageBox.StandardButton.Yes:
            self._store.reset_everything_to_factory()
            self.auto_sw.setChecked(False)

    def _open_config_dir(self) -> None:
        try:
            subprocess.Popen(["xdg-open", str(get_config_dir())])
        except Exception:
            pass
