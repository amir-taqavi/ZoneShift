from __future__ import annotations

from datetime import datetime, timezone
import math
from PyQt6.QtCore import QPointF, QRectF, Qt
from PyQt6.QtGui import QColor, QPainter, QPen
from PyQt6.QtWidgets import QWidget

from zoneshift.models import DayPhase, day_phase, local_datetime


class AnalogClockWidget(QWidget):
    """Apple/Fluent-style live analog clock with automatic Day/Night face & orange second hand."""

    def __init__(self, tz_id: str = "UTC", size: int = 44, show_seconds: bool = True, parent=None) -> None:
        super().__init__(parent)
        self._tz_id = tz_id
        self._utc_now = datetime.now(timezone.utc)
        self._show_seconds = show_seconds
        self.setFixedSize(size, size)

    def update_clock(self, utc_now: datetime, tz_id: str, show_seconds: bool | None = None) -> None:
        self._utc_now = utc_now
        self._tz_id = tz_id
        if show_seconds is not None:
            self._show_seconds = show_seconds
        self.update()

    def paintEvent(self, event) -> None:
        p = QPainter(self)
        p.setRenderHint(QPainter.RenderHint.Antialiasing)

        size = min(self.width(), self.height())
        if size <= 4:
            p.end()
            return

        cx, cy = self.width() / 2.0, self.height() / 2.0
        radius = size / 2.0 - 1.2

        phase = day_phase(self._utc_now, self._tz_id)
        is_night = phase == DayPhase.NIGHT
        dt = local_datetime(self._utc_now, self._tz_id)

        face_color = QColor(24, 30, 46) if is_night else QColor(246, 248, 253)
        rim_color = QColor(255, 255, 255, 55) if is_night else QColor(0, 0, 0, 38)
        p.setBrush(face_color)
        p.setPen(QPen(rim_color, 1.1))
        p.drawEllipse(QRectF(cx - radius, cy - radius, radius * 2, radius * 2))

        tick_color = QColor(255, 255, 255, 165) if is_night else QColor(20, 24, 34, 150)
        for i in range(12):
            angle = i * (math.pi / 6.0) - math.pi / 2.0
            major = i % 3 == 0
            inner = radius * (0.72 if major else 0.82)
            outer = radius * 0.90
            p.setPen(QPen(tick_color, 1.4 if major else 0.8))
            p.drawLine(
                QPointF(cx + math.cos(angle) * inner, cy + math.sin(angle) * inner),
                QPointF(cx + math.cos(angle) * outer, cy + math.sin(angle) * outer),
            )

        primary = QColor(255, 255, 255) if is_night else QColor(20, 24, 34)

        hour_val = (dt.hour % 12) + dt.minute / 60.0
        hour_angle = (hour_val / 12.0) * 2.0 * math.pi - math.pi / 2.0
        p.setPen(QPen(primary, max(1.8, size * 0.052), Qt.PenStyle.SolidLine, Qt.PenCapStyle.RoundCap))
        p.drawLine(
            QPointF(cx, cy),
            QPointF(cx + math.cos(hour_angle) * radius * 0.48, cy + math.sin(hour_angle) * radius * 0.48),
        )

        min_val = dt.minute + dt.second / 60.0
        min_angle = (min_val / 60.0) * 2.0 * math.pi - math.pi / 2.0
        p.setPen(QPen(primary, max(1.3, size * 0.036), Qt.PenStyle.SolidLine, Qt.PenCapStyle.RoundCap))
        p.drawLine(
            QPointF(cx, cy),
            QPointF(cx + math.cos(min_angle) * radius * 0.70, cy + math.sin(min_angle) * radius * 0.70),
        )

        orange = QColor(255, 149, 0)
        if self._show_seconds:
            sec_angle = (dt.second / 60.0) * 2.0 * math.pi - math.pi / 2.0
            p.setPen(QPen(orange, 1.1, Qt.PenStyle.SolidLine, Qt.PenCapStyle.RoundCap))
            p.drawLine(
                QPointF(cx - math.cos(sec_angle) * radius * 0.16, cy - math.sin(sec_angle) * radius * 0.16),
                QPointF(cx + math.cos(sec_angle) * radius * 0.78, cy + math.sin(sec_angle) * radius * 0.78),
            )

        dot_r = max(1.7, size * 0.048)
        p.setBrush(orange)
        p.setPen(Qt.PenStyle.NoPen)
        p.drawEllipse(QRectF(cx - dot_r, cy - dot_r, dot_r * 2, dot_r * 2))
        p.end()
