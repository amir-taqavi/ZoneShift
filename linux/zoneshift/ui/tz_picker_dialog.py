from __future__ import annotations

from datetime import datetime, timezone
from PyQt6.QtCore import Qt
from PyQt6.QtWidgets import (
    QDialog,
    QHBoxLayout,
    QLabel,
    QLineEdit,
    QPushButton,
    QScrollArea,
    QVBoxLayout,
    QWidget,
)

from zoneshift.models import (
    ALL_TIMEZONES,
    PRESET_TIMEZONES,
    TimeZoneEntry,
    day_phase,
    format_date,
    format_relative_to_system,
    format_time,
    format_utc_offset,
    get_system_timezone_id,
)
from zoneshift.ui.styles import day_phase_emoji


class TimeZonePickerDialog(QDialog):
    def __init__(self, title: str, current_tz_id: str, use_24h: bool, parent=None) -> None:
        super().__init__(parent)
        self.setWindowTitle(title)
        self.resize(540, 560)
        self._current_tz = current_tz_id
        self._use_24h = use_24h
        self.selected_tz_id: str | None = None

        root = QVBoxLayout(self)
        root.setContentsMargins(18, 16, 18, 16)
        root.setSpacing(12)

        header = QHBoxLayout()
        title_col = QVBoxLayout()
        title_col.setSpacing(2)
        h_lbl = QLabel(title)
        h_lbl.setStyleSheet("font-size: 17px; font-weight: 700;")
        sys_tz = get_system_timezone_id()
        sub_lbl = QLabel(f"Ubuntu System: {sys_tz} ({format_utc_offset(datetime.now(timezone.utc), sys_tz)})")
        sub_lbl.setStyleSheet("font-size: 11.5px; color: #9fb0cc;")
        title_col.addWidget(h_lbl)
        title_col.addWidget(sub_lbl)
        header.addLayout(title_col)
        header.addStretch()

        cancel_btn = QPushButton("Cancel")
        cancel_btn.clicked.connect(self.reject)
        header.addWidget(cancel_btn)
        root.addLayout(header)

        self.search = QLineEdit()
        self.search.setObjectName("GlassSearch")
        self.search.setPlaceholderText("Search city, country, or zone (New York, Berlin, Dubai, Tehran)...")
        self.search.textChanged.connect(self._populate)
        root.addWidget(self.search)

        self.scroll = QScrollArea()
        self.scroll.setWidgetResizable(True)
        self.container = QWidget()
        self.list_layout = QVBoxLayout(self.container)
        self.list_layout.setContentsMargins(0, 0, 4, 8)
        self.list_layout.setSpacing(7)
        self.scroll.setWidget(self.container)
        root.addWidget(self.scroll)

        self._populate("")

    def _matches(self, entry: TimeZoneEntry, q: str) -> bool:
        if not q:
            return True
        return (
            q in entry.identifier.lower()
            or q in entry.display_label.lower()
            or q in entry.city.lower()
            or q in entry.region.lower()
        )

    def _populate(self, text: str) -> None:
        while self.list_layout.count():
            item = self.list_layout.takeAt(0)
            if item.widget():
                item.widget().deleteLater()

        q = text.strip().lower()
        utc_now = datetime.now(timezone.utc)

        presets = [e for e in PRESET_TIMEZONES if self._matches(e, q)]
        if presets:
            self.list_layout.addWidget(self._section_label("POPULAR REGIONS"))
            for e in presets:
                self.list_layout.addWidget(self._make_row(e, utc_now))

        matching_all = [e for e in ALL_TIMEZONES if self._matches(e, q)]
        label = f"ALL IANA TIME ZONES ({len(matching_all)})" if not q else f"MATCHING TIME ZONES ({len(matching_all)})"
        self.list_layout.addWidget(self._section_label(label))
        for e in matching_all[:120]:
            self.list_layout.addWidget(self._make_row(e, utc_now))
        self.list_layout.addStretch()

    def _section_label(self, text: str) -> QLabel:
        lbl = QLabel(text)
        lbl.setStyleSheet("font-size: 10.5px; font-weight: 700; color: #8fa3c4; padding: 6px 4px 2px 4px;")
        return lbl

    def _make_row(self, entry: TimeZoneEntry, utc_now: datetime) -> QPushButton:
        selected = entry.identifier == self._current_tz
        phase_icon = day_phase_emoji(day_phase(utc_now, entry.identifier))

        btn = QPushButton()
        btn.setCursor(Qt.CursorShape.PointingHandCursor)
        bg = "rgba(10, 132, 255, 0.28)" if selected else "rgba(255, 255, 255, 0.08)"
        border = "rgba(10, 132, 255, 0.65)" if selected else "rgba(255, 255, 255, 0.14)"
        btn.setStyleSheet(
            f"QPushButton {{ background: {bg}; border: 1px solid {border}; border-radius: 14px; text-align: left; padding: 10px 14px; }}"
            "QPushButton:hover { background: rgba(255, 255, 255, 0.15); }"
        )

        row = QHBoxLayout(btn)
        row.setContentsMargins(0, 0, 0, 0)
        row.setSpacing(10)

        left = QVBoxLayout()
        left.setSpacing(2)
        title = f"{phase_icon}  {entry.display_label}" + ("  ✓" if selected else "")
        t_lbl = QLabel(title)
        t_lbl.setStyleSheet("font-size: 13px; font-weight: 600; background: transparent;")
        meta = f"{entry.identifier} · {format_utc_offset(utc_now, entry.identifier)} · {format_relative_to_system(utc_now, entry.identifier)}"
        m_lbl = QLabel(meta)
        m_lbl.setStyleSheet("font-size: 11px; color: #9fb0cc; background: transparent;")
        left.addWidget(t_lbl)
        left.addWidget(m_lbl)
        row.addLayout(left)
        row.addStretch()

        right = QVBoxLayout()
        right.setSpacing(1)
        tm = QLabel(format_time(utc_now, entry.identifier, self._use_24h, include_seconds=False))
        tm.setAlignment(Qt.AlignmentFlag.AlignRight)
        tm.setStyleSheet("font-size: 14px; font-weight: 700; background: transparent;")
        dt = QLabel(format_date(utc_now, entry.identifier))
        dt.setAlignment(Qt.AlignmentFlag.AlignRight)
        dt.setStyleSheet("font-size: 10.5px; color: #9fb0cc; background: transparent;")
        right.addWidget(tm)
        right.addWidget(dt)
        row.addLayout(right)

        btn.setMinimumHeight(54)
        btn.clicked.connect(lambda: self._pick(entry.identifier))
        return btn

    def _pick(self, tz_id: str) -> None:
        self.selected_tz_id = tz_id
        self.accept()
