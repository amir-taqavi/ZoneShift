from __future__ import annotations

from datetime import datetime, timezone
from PyQt6.QtCore import Qt, QTimer
from PyQt6.QtGui import QAction
from PyQt6.QtWidgets import (
    QDialog,
    QFrame,
    QHBoxLayout,
    QLabel,
    QLineEdit,
    QMainWindow,
    QMenu,
    QMessageBox,
    QPushButton,
    QScrollArea,
    QVBoxLayout,
    QWidget,
)

from zoneshift.models import (
    AppRule,
    day_phase,
    format_abbr,
    format_date,
    format_relative_to_system,
    format_time,
    format_utc_offset,
    get_system_timezone_id,
    tz_entry,
)
from zoneshift.services.launcher_service import RuleRuntimeKind, ZoneShiftLinuxStore
from zoneshift.ui.analog_clock import AnalogClockWidget
from zoneshift.ui.app_picker_dialog import AppPickerDialog
from zoneshift.ui.settings_dialog import SettingsDialog
from zoneshift.ui.styles import GlassSwitch, day_phase_emoji, load_app_pixmap
from zoneshift.ui.tz_picker_dialog import TimeZonePickerDialog


class MainWindow(QMainWindow):
    def __init__(self, store: ZoneShiftLinuxStore) -> None:
        super().__init__()
        self._store = store
        self._search_text = ""
        self._card_clock_refs: list[tuple[AppRule, AnalogClockWidget, QLabel, QLabel]] = []

        self.setWindowTitle("ZoneShift")
        self.resize(900, 620)
        self.setMinimumSize(820, 520)

        central = QWidget()
        self.setCentralWidget(central)
        root = QVBoxLayout(central)
        root.setContentsMargins(20, 14, 20, 16)
        root.setSpacing(12)

        # Top Glass Header Bar
        top = QHBoxLayout()
        top.setSpacing(8)
        brand = QLabel("ZoneShift")
        brand.setStyleSheet("font-size: 19px; font-weight: 800;")
        top.addWidget(brand)

        pill = QLabel("Ubuntu / Linux")
        pill.setStyleSheet(
            "font-size: 11px; font-weight: 600; color: #fdba74; background: rgba(233, 84, 32, 0.22);"
            "border: 1px solid rgba(251, 146, 60, 0.45); border-radius: 10px; padding: 2px 9px;"
        )
        top.addWidget(pill)
        top.addStretch()

        self.auto_btn = QPushButton("○ Auto-Watch")
        self.auto_btn.setToolTip("Automatically relaunch configured apps with their assigned time zone whenever opened normally")
        self.auto_btn.clicked.connect(self._toggle_auto_watch)
        top.addWidget(self.auto_btn)

        self.widget_btn = QPushButton("Widget")
        self.widget_btn.setToolTip("Toggle interactive Desktop Glass Widget")
        self.widget_btn.clicked.connect(self._toggle_widget)
        top.addWidget(self.widget_btn)

        self.reset_btn = QPushButton("↺ Reset ▾")
        self.reset_btn.setToolTip("Pause overrides or zero out everything back to Ubuntu system time")
        reset_menu = QMenu(self.reset_btn)
        act_pause = QAction("Pause All & Restore Running Apps", self)
        act_pause.triggered.connect(self._store.pause_and_restore_all)
        act_zero = QAction("Zero Out & Reset Everything...", self)
        act_zero.triggered.connect(self._confirm_zero_out)
        reset_menu.addAction(act_pause)
        reset_menu.addSeparator()
        reset_menu.addAction(act_zero)
        self.reset_btn.setMenu(reset_menu)
        top.addWidget(self.reset_btn)

        settings_btn = QPushButton("⚙ Settings")
        settings_btn.clicked.connect(self._open_settings)
        top.addWidget(settings_btn)

        add_btn = QPushButton("+ Add App")
        add_btn.setObjectName("ProminentBtn")
        add_btn.clicked.connect(self._open_add_app)
        top.addWidget(add_btn)
        root.addLayout(top)

        # Hero System Clock Card
        hero = QFrame()
        hero.setObjectName("HeroCard")
        hero_row = QHBoxLayout(hero)
        hero_row.setContentsMargins(20, 16, 20, 16)
        hero_row.setSpacing(16)

        self.sys_analog = AnalogClockWidget(get_system_timezone_id(), size=56)
        hero_row.addWidget(self.sys_analog)

        hero_mid = QVBoxLayout()
        hero_mid.setSpacing(4)
        hero_title_row = QHBoxLayout()
        hero_title_row.setSpacing(8)
        ht = QLabel("Ubuntu System Clock")
        ht.setStyleSheet("font-size: 16px; font-weight: 700;")
        untouched = QLabel("✓ Untouched")
        untouched.setStyleSheet(
            "font-size: 11px; font-weight: 700; color: #4ade80; background: rgba(34, 197, 94, 0.18);"
            "border: 1px solid rgba(74, 222, 128, 0.35); border-radius: 10px; padding: 2px 9px;"
        )
        hero_title_row.addWidget(ht)
        hero_title_row.addWidget(untouched)
        hero_title_row.addStretch()
        hero_mid.addLayout(hero_title_row)

        self.sys_meta_lbl = QLabel("")
        self.sys_meta_lbl.setStyleSheet("font-size: 12.5px; color: #9fb0cc;")
        hero_mid.addWidget(self.sys_meta_lbl)
        hero_row.addLayout(hero_mid, 1)

        stats_pill = QFrame()
        stats_pill.setObjectName("StatsPill")
        sp_col = QVBoxLayout(stats_pill)
        sp_col.setContentsMargins(14, 7, 14, 7)
        sp_col.setSpacing(1)
        self.shifted_lbl = QLabel("")
        self.shifted_lbl.setAlignment(Qt.AlignmentFlag.AlignRight)
        self.shifted_lbl.setStyleSheet("font-size: 11.5px; font-weight: 700;")
        self.rules_count_lbl = QLabel("")
        self.rules_count_lbl.setAlignment(Qt.AlignmentFlag.AlignRight)
        self.rules_count_lbl.setStyleSheet("font-size: 10.5px; color: #9fb0cc;")
        sp_col.addWidget(self.shifted_lbl)
        sp_col.addWidget(self.rules_count_lbl)
        hero_row.addWidget(stats_pill)

        self.sys_time_lbl = QLabel("")
        self.sys_time_lbl.setStyleSheet("font-size: 30px; font-weight: 800;")
        hero_row.addWidget(self.sys_time_lbl)
        root.addWidget(hero)

        # Search box (visible when >2 rules)
        self.search_box = QLineEdit()
        self.search_box.setObjectName("GlassSearch")
        self.search_box.setPlaceholderText("Filter apps or time zones...")
        self.search_box.textChanged.connect(self._on_search_changed)
        self.search_box.setVisible(False)
        root.addWidget(self.search_box)

        # Rules Scroll Area
        self.scroll = QScrollArea()
        self.scroll.setWidgetResizable(True)
        self.rules_host = QWidget()
        self.rules_layout = QVBoxLayout(self.rules_host)
        self.rules_layout.setContentsMargins(0, 0, 4, 12)
        self.rules_layout.setSpacing(10)
        self.scroll.setWidget(self.rules_host)
        root.addWidget(self.scroll, 1)

        # Empty State Card
        self.empty_card = QFrame()
        self.empty_card.setObjectName("HeroCard")
        ec_layout = QVBoxLayout(self.empty_card)
        ec_layout.setContentsMargins(28, 32, 28, 32)
        ec_layout.setSpacing(12)
        ec_layout.setAlignment(Qt.AlignmentFlag.AlignCenter)

        em_icon = QLabel("🕒")
        em_icon.setAlignment(Qt.AlignmentFlag.AlignCenter)
        em_icon.setStyleSheet("font-size: 44px;")
        em_title = QLabel("Different Time Zones, Per App")
        em_title.setAlignment(Qt.AlignmentFlag.AlignCenter)
        em_title.setStyleSheet("font-size: 22px; font-weight: 800;")
        em_desc = QLabel(
            "Keep Telegram on US time, Chrome or Firefox on Europe time, and Blender or Calendar on Dubai or Tehran time — "
            "while your Ubuntu system clock stays completely untouched."
        )
        em_desc.setAlignment(Qt.AlignmentFlag.AlignCenter)
        em_desc.setWordWrap(True)
        em_desc.setMaximumWidth(500)
        em_desc.setStyleSheet("font-size: 13px; color: #9fb0cc;")

        em_btn = QPushButton("+ Add Your First App")
        em_btn.setObjectName("ProminentBtn")
        em_btn.setStyleSheet("padding: 10px 20px; font-size: 14px; border-radius: 15px;")
        em_btn.clicked.connect(self._open_add_app)

        self.quick_lbl = QLabel("Quick Add Detected Ubuntu Apps")
        self.quick_lbl.setAlignment(Qt.AlignmentFlag.AlignCenter)
        self.quick_lbl.setStyleSheet("font-size: 11.5px; font-weight: 600; color: #9fb0cc; margin-top: 10px;")
        self.quick_row = QHBoxLayout()
        self.quick_row.setSpacing(8)
        self.quick_row.setAlignment(Qt.AlignmentFlag.AlignCenter)

        ec_layout.addWidget(em_icon)
        ec_layout.addWidget(em_title)
        ec_layout.addWidget(em_desc)
        ec_layout.addWidget(em_btn, 0, Qt.AlignmentFlag.AlignCenter)
        ec_layout.addWidget(self.quick_lbl)
        ec_layout.addLayout(self.quick_row)
        root.addWidget(self.empty_card, 1)

        # Floating Glass Toast Banner
        self.banner_frame = QFrame()
        self.banner_frame.setStyleSheet(
            "QFrame { background: rgba(16, 30, 54, 235); border: 1px solid rgba(255,255,255,48); border-radius: 16px; }"
        )
        b_row = QHBoxLayout(self.banner_frame)
        b_row.setContentsMargins(14, 8, 12, 8)
        self.banner_icon = QLabel("✓")
        self.banner_icon.setStyleSheet("font-weight: 700; color: #4ade80; border: none; background: transparent;")
        self.banner_lbl = QLabel("")
        self.banner_lbl.setStyleSheet("font-size: 12.5px; border: none; background: transparent;")
        b_close = QPushButton("✕")
        b_close.setFixedSize(24, 22)
        b_close.setStyleSheet("padding: 0px; border: none; background: transparent; color: #9fb0cc;")
        b_close.clicked.connect(self._store.dismiss_banner)
        b_row.addWidget(self.banner_icon)
        b_row.addWidget(self.banner_lbl, 1)
        b_row.addWidget(b_close)
        self.banner_frame.setVisible(False)
        root.addWidget(self.banner_frame)

        self._store.subscribe(self.rebuild_ui)

        # 1s live clock tick
        self._clock_timer = QTimer(self)
        self._clock_timer.timeout.connect(self._refresh_clocks_only)
        self._clock_timer.start(1000)

        # 1.8s process monitor / Auto-Watch tick
        self._monitor_timer = QTimer(self)
        self._monitor_timer.timeout.connect(self._store.monitor_tick)
        self._monitor_timer.start(1800)

        self.rebuild_ui()

    def _refresh_clocks_only(self) -> None:
        utc_now = datetime.now(timezone.utc)
        sys_tz = get_system_timezone_id()
        use_24h = self._store.config.use_24_hour_clock

        self.sys_analog.update_clock(utc_now, sys_tz)
        self.sys_time_lbl.setText(format_time(utc_now, sys_tz, use_24h, include_seconds=True))
        emoji = day_phase_emoji(day_phase(utc_now, sys_tz))
        self.sys_meta_lbl.setText(
            f"{emoji}  {tz_entry(sys_tz).display_label}  ·  {format_utc_offset(utc_now, sys_tz)}  ·  {format_date(utc_now, sys_tz)}"
        )

        for rule, analog, dig_lbl, dt_lbl in self._card_clock_refs:
            eff_tz = rule.time_zone_id if rule.is_enabled else sys_tz
            analog.update_clock(utc_now, eff_tz)
            dig_lbl.setText(format_time(utc_now, eff_tz, use_24h, include_seconds=True))
            dt_lbl.setText(f"{format_date(utc_now, eff_tz)}  ·  {format_abbr(utc_now, eff_tz)}")

    def rebuild_ui(self) -> None:
        utc_now = datetime.now(timezone.utc)
        sys_tz = get_system_timezone_id()

        auto_on = self._store.config.global_auto_watch
        self.auto_btn.setText("● Auto-Watch" if auto_on else "○ Auto-Watch")
        self.auto_btn.setStyleSheet(
            "background: rgba(99, 102, 241, 0.36); border: 1px solid rgba(129, 140, 248, 0.6);" if auto_on else ""
        )

        w_on = self._store.config.show_desktop_widget
        self.widget_btn.setText("Widget ●" if w_on else "Widget")
        self.widget_btn.setStyleSheet(
            "background: rgba(10, 132, 255, 0.34); border: 1px solid rgba(56, 189, 248, 0.55);" if w_on else ""
        )

        active = self._store.active_shifted_count
        self.shifted_lbl.setText(f"● {active} Shifted")
        self.shifted_lbl.setStyleSheet(
            f"font-size: 11.5px; font-weight: 700; color: {'#4ade80' if active > 0 else '#94a3b8'};"
        )
        n = len(self._store.config.rules)
        self.rules_count_lbl.setText(f"{n} App{'s' if n != 1 else ''} Configured")

        if self._store.banner_message:
            self.banner_lbl.setText(self._store.banner_message)
            self.banner_icon.setText("⚠" if self._store.banner_is_error else "✓")
            self.banner_icon.setStyleSheet(
                f"font-weight: 700; color: {'#fb923c' if self._store.banner_is_error else '#4ade80'}; border: none; background: transparent;"
            )
            self.banner_frame.setVisible(True)
        else:
            self.banner_frame.setVisible(False)

        self.search_box.setVisible(n > 2)

        self._card_clock_refs.clear()
        while self.rules_layout.count():
            item = self.rules_layout.takeAt(0)
            if item.widget():
                item.widget().deleteLater()

        if n == 0:
            self.scroll.setVisible(False)
            self.empty_card.setVisible(True)
            self._populate_quick_add()
        else:
            self.empty_card.setVisible(False)
            self.scroll.setVisible(True)
            for rule in self._store.config.rules:
                if self._matches_search(rule):
                    self.rules_layout.addWidget(self._build_rule_card(rule, utc_now, sys_tz))
            self.rules_layout.addStretch()

        self._refresh_clocks_only()

    def _matches_search(self, rule: AppRule) -> bool:
        q = self._search_text.strip().lower()
        if not q:
            return True
        return (
            q in rule.app_name.lower()
            or q in rule.time_zone_id.lower()
            or q in tz_entry(rule.time_zone_id).display_label.lower()
        )

    def _populate_quick_add(self) -> None:
        while self.quick_row.count():
            item = self.quick_row.takeAt(0)
            if item.widget():
                item.widget().deleteLater()

        candidates = [
            ("telegram", "America/New_York", "US East"),
            ("chrome", "Europe/Berlin", "Europe"),
            ("firefox", "Europe/London", "London"),
            ("blender", "Asia/Dubai", "Dubai"),
            ("code", "Asia/Tehran", "Tehran"),
            ("slack", "America/Los_Angeles", "US West"),
        ]
        added = 0
        for kw, tz_id, badge in candidates:
            match = next((a for a in self._store.installed_apps if kw in a.name.lower()), None)
            if not match:
                continue
            btn = QPushButton(f"{match.name} · {badge}")
            btn.clicked.connect(lambda _=False, a=match, z=tz_id: self._store.add_rule(a, z))
            self.quick_row.addWidget(btn)
            added += 1
            if added >= 4:
                break

        self.quick_lbl.setVisible(added > 0)

    def _build_rule_card(self, rule: AppRule, utc_now: datetime, sys_tz: str) -> QFrame:
        state = self._store.state_for(rule)
        eff_tz = rule.time_zone_id if rule.is_enabled else sys_tz
        phase = day_phase(utc_now, eff_tz)

        card = QFrame()
        if state.kind == RuleRuntimeKind.RUNNING_SHIFTED:
            card.setObjectName("GlassCardShifted")
        elif state.kind in (RuleRuntimeKind.NEEDS_RELAUNCH, RuleRuntimeKind.NEEDS_RESTORE):
            card.setObjectName("GlassCardWarning")
        else:
            card.setObjectName("GlassCard")

        row = QHBoxLayout(card)
        row.setContentsMargins(16, 13, 16, 13)
        row.setSpacing(14)

        # App Icon
        icon_lbl = QLabel()
        icon_lbl.setPixmap(load_app_pixmap(rule.icon_path, rule.app_name, 44))
        icon_lbl.setFixedSize(44, 44)
        row.addWidget(icon_lbl)

        # Middle Info
        info = QVBoxLayout()
        info.setSpacing(5)
        t_row = QHBoxLayout()
        t_row.setSpacing(8)
        name_lbl = QLabel(rule.app_name)
        name_lbl.setStyleSheet(
            f"font-size: 15px; font-weight: 700; color: {'#ffffff' if rule.is_enabled else '#94a3b8'};"
        )
        t_row.addWidget(name_lbl)

        st_color = {
            RuleRuntimeKind.RUNNING_SHIFTED: ("#4ade80", "rgba(34,197,94,0.18)"),
            RuleRuntimeKind.RUNNING_UNMANAGED: ("#38bdf8", "rgba(56,189,248,0.18)"),
            RuleRuntimeKind.NEEDS_RELAUNCH: ("#fb923c", "rgba(249,115,22,0.22)"),
            RuleRuntimeKind.NEEDS_RESTORE: ("#fb923c", "rgba(249,115,22,0.22)"),
            RuleRuntimeKind.TRANSITIONING: ("#c084fc", "rgba(192,132,252,0.22)"),
        }.get(state.kind, ("#94a3b8", "rgba(148,163,184,0.18)"))

        st_pill = QLabel(state.label)
        st_pill.setStyleSheet(
            f"font-size: 11px; font-weight: 600; color: {st_color[0]}; background: {st_color[1]}; border-radius: 9px; padding: 2px 8px;"
        )
        t_row.addWidget(st_pill)

        if rule.is_enabled and rule.auto_watch and self._store.config.global_auto_watch:
            auto_badge = QLabel("Auto")
            auto_badge.setStyleSheet(
                "font-size: 10.5px; font-weight: 700; color: #a5b4fc; background: rgba(99,102,241,0.22); border-radius: 9px; padding: 2px 7px;"
            )
            t_row.addWidget(auto_badge)
        t_row.addStretch()
        info.addLayout(t_row)

        tz_row = QHBoxLayout()
        tz_row.setSpacing(8)
        tz_e = tz_entry(rule.time_zone_id)
        tz_btn = QPushButton(f"{day_phase_emoji(phase)}  {tz_e.display_label}  ·  {format_utc_offset(utc_now, rule.time_zone_id)}  ▾")
        tz_btn.setObjectName("TzPillBtn")
        tz_btn.clicked.connect(lambda _=False, r=rule: self._pick_tz_for_rule(r))
        tz_row.addWidget(tz_btn)

        rel = QLabel(format_relative_to_system(utc_now, rule.time_zone_id, sys_tz))
        rel.setStyleSheet("font-size: 11.5px; color: #9fb0cc;")
        tz_row.addWidget(rel)
        tz_row.addStretch()
        info.addLayout(tz_row)
        row.addLayout(info, 1)

        # Analog + Digital clock
        analog = AnalogClockWidget(eff_tz, size=40)
        row.addWidget(analog)

        clock_col = QVBoxLayout()
        clock_col.setSpacing(1)
        dig_lbl = QLabel(format_time(utc_now, eff_tz, self._store.config.use_24_hour_clock, include_seconds=True))
        dig_lbl.setAlignment(Qt.AlignmentFlag.AlignRight)
        dig_lbl.setMinimumWidth(112)
        dig_lbl.setStyleSheet(
            f"font-size: 18px; font-weight: 700; color: {'#ffffff' if rule.is_enabled else '#94a3b8'};"
        )
        dt_lbl = QLabel(f"{format_date(utc_now, eff_tz)}  ·  {format_abbr(utc_now, eff_tz)}")
        dt_lbl.setAlignment(Qt.AlignmentFlag.AlignRight)
        dt_lbl.setStyleSheet("font-size: 11px; color: #9fb0cc;")
        clock_col.addWidget(dig_lbl)
        clock_col.addWidget(dt_lbl)
        row.addLayout(clock_col)

        self._card_clock_refs.append((rule, analog, dig_lbl, dt_lbl))

        # Right Actions
        sw = GlassSwitch(rule.is_enabled)
        sw.clicked.connect(lambda _=False, rid=rule.id, s=sw: self._store.set_enabled(rid, s.isChecked()))
        row.addWidget(sw)

        if state.kind == RuleRuntimeKind.RUNNING_SHIFTED:
            act_btn = QPushButton("↺ Reset")
            act_btn.setMinimumWidth(92)
            act_btn.clicked.connect(lambda _=False, r=rule: self._store.restore_to_system_time(r, disable_rule=True))
        elif state.kind == RuleRuntimeKind.NEEDS_RESTORE:
            act_btn = QPushButton("↺ Restore")
            act_btn.setObjectName("WarningBtn")
            act_btn.setMinimumWidth(92)
            act_btn.clicked.connect(lambda _=False, r=rule: self._store.restore_to_system_time(r, disable_rule=True))
        else:
            act_btn = QPushButton("↻ Relaunch" if state.is_running else "▶ Launch")
            act_btn.setObjectName("WarningBtn" if state.kind == RuleRuntimeKind.NEEDS_RELAUNCH else "ProminentBtn")
            act_btn.setMinimumWidth(92)
            act_btn.setEnabled(rule.is_enabled and state.kind != RuleRuntimeKind.TRANSITIONING)
            act_btn.clicked.connect(lambda _=False, r=rule: self._store.launch_or_relaunch(r))
        row.addWidget(act_btn)

        more_btn = QPushButton("•••")
        more_btn.setFixedWidth(36)
        more_btn.setStyleSheet("padding: 5px 0px;")
        menu = QMenu(more_btn)
        m_launch = QAction("Relaunch with Assigned TZ" if state.is_running else "Launch with Assigned TZ", self)
        m_launch.triggered.connect(lambda _=False, r=rule: self._store.launch_or_relaunch(r))
        m_reset = QAction("Reset to Ubuntu System Time", self)
        m_reset.triggered.connect(lambda _=False, r=rule: self._store.restore_to_system_time(r, disable_rule=True))
        m_auto = QAction("Auto-Watch This App", self)
        m_auto.setCheckable(True)
        m_auto.setChecked(rule.auto_watch)
        m_auto.triggered.connect(lambda checked, rid=rule.id: self._store.set_auto_watch(rid, checked))
        m_del = QAction("Remove Rule", self)
        m_del.triggered.connect(lambda _=False, r=rule: self._store.remove_rule(r))
        menu.addAction(m_launch)
        menu.addAction(m_reset)
        menu.addSeparator()
        menu.addAction(m_auto)
        menu.addSeparator()
        menu.addAction(m_del)
        more_btn.setMenu(menu)
        row.addWidget(more_btn)

        return card

    def _pick_tz_for_rule(self, rule: AppRule) -> None:
        dlg = TimeZonePickerDialog(
            f"Time Zone for {rule.app_name}",
            rule.time_zone_id,
            self._store.config.use_24_hour_clock,
            self,
        )
        if dlg.exec() == QDialog.DialogCode.Accepted and dlg.selected_tz_id:
            self._store.update_timezone(rule.id, dlg.selected_tz_id)

    def _on_search_changed(self, text: str) -> None:
        self._search_text = text
        self.rebuild_ui()

    def _toggle_auto_watch(self) -> None:
        self._store.config.global_auto_watch = not self._store.config.global_auto_watch
        self._store.save(notify_widget=True)

    def _toggle_widget(self) -> None:
        self._store.config.show_desktop_widget = not self._store.config.show_desktop_widget
        self._store.save(notify_widget=True)

    def _open_add_app(self) -> None:
        dlg = AppPickerDialog(self._store, self)
        dlg.exec()

    def _open_settings(self) -> None:
        dlg = SettingsDialog(self._store, self)
        dlg.exec()

    def _confirm_zero_out(self) -> None:
        ans = QMessageBox.warning(
            self,
            "Zero Out & Reset Everything?",
            "This disables Auto-Watch, restores any shifted running apps back to Ubuntu system time, and removes all saved rules.",
            QMessageBox.StandardButton.Yes | QMessageBox.StandardButton.Cancel,
        )
        if ans == QMessageBox.StandardButton.Yes:
            self._store.reset_everything_to_factory()

    def closeEvent(self, event) -> None:
        # Keep running in System Tray / Desktop Widget when window closes
        event.ignore()
        self.hide()
