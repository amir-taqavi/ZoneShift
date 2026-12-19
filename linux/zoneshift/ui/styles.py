from __future__ import annotations

from pathlib import Path
from PyQt6.QtCore import QRectF, Qt
from PyQt6.QtGui import QColor, QIcon, QLinearGradient, QPainter, QPainterPath, QPen, QPixmap
from PyQt6.QtWidgets import QCheckBox

from zoneshift.models import DayPhase

APP_STYLESHEET = """
QMainWindow, QDialog {
    background: qlineargradient(x1:0, y1:0, x2:1, y2:1,
        stop:0 #0b1324, stop:0.48 #11223d, stop:1 #0b1628);
    color: #f4f7ff;
    font-family: "Ubuntu", "Inter", "Cantarell", "Noto Sans", sans-serif;
}

QWidget {
    color: #f4f7ff;
}

QScrollArea {
    background: transparent;
    border: none;
}

QScrollArea > QWidget > QWidget {
    background: transparent;
}

QScrollBar:vertical {
    background: transparent;
    width: 8px;
    margin: 4px 2px 4px 2px;
}
QScrollBar::handle:vertical {
    background: rgba(255, 255, 255, 0.22);
    border-radius: 4px;
    min-height: 28px;
}
QScrollBar::handle:vertical:hover {
    background: rgba(255, 255, 255, 0.36);
}
QScrollBar::add-line:vertical, QScrollBar::sub-line:vertical {
    height: 0px;
}

QFrame#GlassCard {
    background: rgba(255, 255, 255, 0.085);
    border: 1px solid rgba(255, 255, 255, 0.16);
    border-radius: 20px;
}

QFrame#GlassCardShifted {
    background: rgba(34, 197, 94, 0.09);
    border: 1px solid rgba(74, 222, 128, 0.40);
    border-radius: 20px;
}

QFrame#GlassCardWarning {
    background: rgba(249, 115, 22, 0.10);
    border: 1px solid rgba(251, 146, 60, 0.48);
    border-radius: 20px;
}

QFrame#HeroCard {
    background: rgba(255, 255, 255, 0.10);
    border: 1px solid rgba(255, 255, 255, 0.20);
    border-radius: 24px;
}

QFrame#StatsPill {
    background: rgba(255, 255, 255, 0.09);
    border: 1px solid rgba(255, 255, 255, 0.16);
    border-radius: 16px;
}

QLineEdit#GlassSearch {
    background: rgba(255, 255, 255, 0.08);
    border: 1px solid rgba(255, 255, 255, 0.16);
    border-radius: 14px;
    padding: 8px 14px;
    color: #ffffff;
    font-size: 13px;
}
QLineEdit#GlassSearch:focus {
    border: 1px solid rgba(10, 132, 255, 0.75);
    background: rgba(255, 255, 255, 0.11);
}

QPushButton {
    background: rgba(255, 255, 255, 0.10);
    border: 1px solid rgba(255, 255, 255, 0.18);
    border-radius: 13px;
    padding: 6px 13px;
    color: #f4f7ff;
    font-size: 12.5px;
    font-weight: 600;
}
QPushButton:hover {
    background: rgba(255, 255, 255, 0.18);
}
QPushButton:pressed {
    background: rgba(255, 255, 255, 0.24);
}
QPushButton:disabled {
    color: rgba(244, 247, 255, 0.40);
    background: rgba(255, 255, 255, 0.05);
}

QPushButton#ProminentBtn {
    background: #0a84ff;
    border: 1px solid rgba(255, 255, 255, 0.28);
    color: #ffffff;
}
QPushButton#ProminentBtn:hover {
    background: #2b97ff;
}
QPushButton#ProminentBtn:disabled {
    background: rgba(10, 132, 255, 0.32);
    color: rgba(255, 255, 255, 0.48);
}

QPushButton#WarningBtn {
    background: #ea580c;
    border: 1px solid rgba(255, 255, 255, 0.24);
    color: #ffffff;
}
QPushButton#WarningBtn:hover {
    background: #f97316;
}

QPushButton#DangerBtn {
    background: rgba(229, 57, 53, 0.85);
    border: 1px solid rgba(255, 138, 128, 0.40);
    color: #ffffff;
}
QPushButton#DangerBtn:hover {
    background: rgba(239, 68, 68, 0.95);
}

QPushButton#TzPillBtn {
    background: rgba(255, 255, 255, 0.11);
    border: 1px solid rgba(255, 255, 255, 0.18);
    border-radius: 12px;
    padding: 4px 10px;
    font-size: 12px;
    font-weight: 500;
}
QPushButton#TzPillBtn:hover {
    background: rgba(255, 255, 255, 0.20);
}

QMenu {
    background: #132038;
    border: 1px solid rgba(255, 255, 255, 0.18);
    border-radius: 12px;
    padding: 6px;
    color: #f4f7ff;
}
QMenu::item {
    padding: 7px 14px;
    border-radius: 8px;
}
QMenu::item:selected {
    background: rgba(10, 132, 255, 0.35);
}
QMenu::separator {
    height: 1px;
    background: rgba(255, 255, 255, 0.12);
    margin: 4px 8px;
}
"""


def day_phase_emoji(phase: DayPhase) -> str:
    return {
        DayPhase.DAWN: "🌅",
        DayPhase.DAY: "☀️",
        DayPhase.EVENING: "🌇",
        DayPhase.NIGHT: "🌙",
    }[phase]


def create_zoneshift_icon(size: int = 64) -> QIcon:
    pix = QPixmap(size, size)
    pix.fill(Qt.GlobalColor.transparent)
    p = QPainter(pix)
    p.setRenderHint(QPainter.RenderHint.Antialiasing)

    pad = size * 0.08
    rect = QRectF(pad, pad, size - pad * 2, size - pad * 2)
    path = QPainterPath()
    path.addRoundedRect(rect, rect.width() * 0.24, rect.height() * 0.24)

    grad = QLinearGradient(rect.topLeft(), rect.bottomRight())
    grad.setColorAt(0.0, QColor(33, 54, 143))
    grad.setColorAt(0.55, QColor(24, 114, 173))
    grad.setColorAt(1.0, QColor(18, 163, 168))
    p.fillPath(path, grad)

    p.setPen(QPen(QColor(255, 255, 255, 70), max(1.0, size * 0.02)))
    p.drawPath(path)

    cx, cy = size / 2.0, size / 2.0
    r = rect.width() * 0.34
    p.setBrush(QColor(255, 255, 255, 42))
    p.setPen(Qt.PenStyle.NoPen)
    p.drawEllipse(QRectF(cx - r, cy - r, r * 2, r * 2))

    # Hour & minute hands
    p.setPen(QPen(Qt.GlobalColor.white, max(1.6, size * 0.045), Qt.PenStyle.SolidLine, Qt.PenCapStyle.RoundCap))
    p.drawLine(int(cx), int(cy), int(cx - r * 0.35), int(cy - r * 0.42))
    p.drawLine(int(cx), int(cy), int(cx + r * 0.56), int(cy - r * 0.32))

    # Warm gold shifted hand
    p.setPen(QPen(QColor(255, 204, 77), max(1.3, size * 0.032), Qt.PenStyle.SolidLine, Qt.PenCapStyle.RoundCap))
    p.drawLine(int(cx), int(cy), int(cx + r * 0.32), int(cy + r * 0.50))

    p.end()
    return QIcon(pix)


def load_app_pixmap(icon_path: str, app_name: str, size: int = 40) -> QPixmap:
    if icon_path and Path(icon_path).exists():
        icon = QIcon(icon_path)
        pix = icon.pixmap(size, size)
        if not pix.isNull():
            return pix

    # Try freedesktop theme icon by lowercase name
    theme_icon = QIcon.fromTheme(app_name.lower().replace(" ", "-"))
    if not theme_icon.isNull():
        pix = theme_icon.pixmap(size, size)
        if not pix.isNull():
            return pix

    # Crisp monogram fallback badge
    pix = QPixmap(size, size)
    pix.fill(Qt.GlobalColor.transparent)
    p = QPainter(pix)
    p.setRenderHint(QPainter.RenderHint.Antialiasing)
    rect = QRectF(1, 1, size - 2, size - 2)
    path = QPainterPath()
    path.addRoundedRect(rect, size * 0.25, size * 0.25)
    grad = QLinearGradient(rect.topLeft(), rect.bottomRight())
    grad.setColorAt(0.0, QColor(37, 99, 235, 220))
    grad.setColorAt(1.0, QColor(14, 165, 233, 220))
    p.fillPath(path, grad)
    p.setPen(Qt.GlobalColor.white)
    font = p.font()
    font.setBold(True)
    font.setPixelSize(int(size * 0.46))
    p.setFont(font)
    letter = (app_name[:1] or "?").upper()
    p.drawText(rect, Qt.AlignmentFlag.AlignCenter, letter)
    p.end()
    return pix


class GlassSwitch(QCheckBox):
    """Sleek Apple/GNOME-inspired pill toggle switch."""

    def __init__(self, checked: bool = False, parent=None) -> None:
        super().__init__(parent)
        self.setChecked(checked)
        self.setFixedSize(40, 22)
        self.setCursor(Qt.CursorShape.PointingHandCursor)

    def hitButton(self, pos) -> bool:
        return self.rect().contains(pos)

    def paintEvent(self, event) -> None:
        p = QPainter(self)
        p.setRenderHint(QPainter.RenderHint.Antialiasing)

        rect = QRectF(1, 1, self.width() - 2, self.height() - 2)
        track_color = QColor(10, 132, 255) if self.isChecked() else QColor(255, 255, 255, 52)
        p.setBrush(track_color)
        p.setPen(QPen(QColor(255, 255, 255, 70), 1.0))
        p.drawRoundedRect(rect, rect.height() / 2, rect.height() / 2)

        knob_d = rect.height() - 4
        knob_x = rect.right() - knob_d - 2 if self.isChecked() else rect.left() + 2
        p.setBrush(QColor(255, 255, 255))
        p.setPen(Qt.PenStyle.NoPen)
        p.drawEllipse(QRectF(knob_x, rect.top() + 2, knob_d, knob_d))
        p.end()
