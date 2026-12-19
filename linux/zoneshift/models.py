from __future__ import annotations

from dataclasses import dataclass, field, asdict
from datetime import datetime, timezone
from enum import Enum
import os
from pathlib import Path
import uuid
from zoneinfo import ZoneInfo, available_timezones


class DayPhase(str, Enum):
    DAWN = "dawn"
    DAY = "day"
    EVENING = "evening"
    NIGHT = "night"


class WidgetPinMode(str, Enum):
    DESKTOP = "desktop"
    FLOATING = "floating"


class WidgetSizeMode(str, Enum):
    COMPACT = "compact"
    EXPANDED = "expanded"


@dataclass
class InstalledApp:
    name: str
    exec_cmd: str
    desktop_id: str
    icon_name: str = ""
    icon_path: str = ""
    source: str = "System"
    is_flatpak: bool = False
    is_snap: bool = False


@dataclass
class AppRule:
    app_name: str
    exec_cmd: str
    desktop_id: str
    time_zone_id: str = "America/New_York"
    icon_path: str = ""
    is_enabled: bool = True
    auto_watch: bool = True
    is_flatpak: bool = False
    id: str = field(default_factory=lambda: str(uuid.uuid4()))

    def to_dict(self) -> dict:
        return asdict(self)

    @classmethod
    def from_dict(cls, data: dict) -> "AppRule":
        return cls(
            id=data.get("id", str(uuid.uuid4())),
            app_name=data.get("app_name", ""),
            exec_cmd=data.get("exec_cmd", ""),
            desktop_id=data.get("desktop_id", ""),
            time_zone_id=data.get("time_zone_id", "America/New_York"),
            icon_path=data.get("icon_path", ""),
            is_enabled=bool(data.get("is_enabled", True)),
            auto_watch=bool(data.get("auto_watch", True)),
            is_flatpak=bool(data.get("is_flatpak", False)),
        )


@dataclass
class AppConfig:
    rules: list[AppRule] = field(default_factory=list)
    global_auto_watch: bool = False
    show_desktop_widget: bool = False
    widget_pin_mode: str = WidgetPinMode.DESKTOP.value
    widget_size_mode: str = WidgetSizeMode.EXPANDED.value
    widget_x: int | None = None
    widget_y: int | None = None
    use_24_hour_clock: bool = False

    def to_dict(self) -> dict:
        return {
            "rules": [r.to_dict() for r in self.rules],
            "global_auto_watch": self.global_auto_watch,
            "show_desktop_widget": self.show_desktop_widget,
            "widget_pin_mode": self.widget_pin_mode,
            "widget_size_mode": self.widget_size_mode,
            "widget_x": self.widget_x,
            "widget_y": self.widget_y,
            "use_24_hour_clock": self.use_24_hour_clock,
        }

    @classmethod
    def from_dict(cls, data: dict) -> "AppConfig":
        raw_rules = data.get("rules", [])
        return cls(
            rules=[AppRule.from_dict(r) for r in raw_rules if isinstance(r, dict)],
            global_auto_watch=bool(data.get("global_auto_watch", False)),
            show_desktop_widget=bool(data.get("show_desktop_widget", False)),
            widget_pin_mode=str(data.get("widget_pin_mode", WidgetPinMode.DESKTOP.value)),
            widget_size_mode=str(data.get("widget_size_mode", WidgetSizeMode.EXPANDED.value)),
            widget_x=data.get("widget_x"),
            widget_y=data.get("widget_y"),
            use_24_hour_clock=bool(data.get("use_24_hour_clock", False)),
        )


@dataclass(frozen=True)
class TimeZoneEntry:
    identifier: str
    city: str
    region: str
    display_label: str
    is_preset: bool = False


PRESET_SPECS: list[tuple[str, str]] = [
    ("America/New_York", "US Eastern — New York"),
    ("America/Chicago", "US Central — Chicago"),
    ("America/Los_Angeles", "US Pacific — Los Angeles"),
    ("Europe/London", "UK — London"),
    ("Europe/Berlin", "Central Europe — Berlin"),
    ("Europe/Paris", "Central Europe — Paris"),
    ("Europe/Amsterdam", "Central Europe — Amsterdam"),
    ("Europe/Istanbul", "Turkey — Istanbul"),
    ("Asia/Tehran", "Iran — Tehran"),
    ("Asia/Dubai", "UAE — Dubai"),
    ("Asia/Singapore", "Singapore"),
    ("Asia/Tokyo", "Japan — Tokyo"),
    ("Australia/Sydney", "Australia — Sydney"),
    ("UTC", "UTC — Coordinated Universal Time"),
]


def _make_entry(tz_id: str, preset_map: dict[str, str]) -> TimeZoneEntry:
    parts = tz_id.split("/")
    region = parts[0].replace("_", " ") if len(parts) > 1 else "Global"
    city = parts[-1].replace("_", " ")
    label = preset_map.get(tz_id, f"{city} — {region}" if len(parts) > 1 else tz_id)
    return TimeZoneEntry(
        identifier=tz_id,
        city=city,
        region=region,
        display_label=label,
        is_preset=tz_id in preset_map,
    )


_PRESET_MAP = dict(PRESET_SPECS)
PRESET_TIMEZONES: list[TimeZoneEntry] = [_make_entry(tz_id, _PRESET_MAP) for tz_id, _ in PRESET_SPECS]
ALL_TIMEZONES: list[TimeZoneEntry] = [
    _make_entry(tz_id, _PRESET_MAP) for tz_id in sorted(available_timezones())
]
_TZ_BY_ID: dict[str, TimeZoneEntry] = {e.identifier: e for e in ALL_TIMEZONES}


def get_system_timezone_id() -> str:
    # Check /etc/timezone first (Ubuntu/Debian standard)
    etc_tz = Path("/etc/timezone")
    if etc_tz.exists():
        try:
            text = etc_tz.read_text(encoding="utf-8").strip()
            if text and text in _TZ_BY_ID:
                return text
        except OSError:
            pass

    # Fallback: resolve /etc/localtime symlink
    localtime = Path("/etc/localtime")
    try:
        resolved = str(localtime.resolve())
        marker = "zoneinfo/"
        if marker in resolved:
            candidate = resolved.split(marker, 1)[1]
            if candidate in _TZ_BY_ID:
                return candidate
    except OSError:
        pass

    env_tz = os.environ.get("TZ", "").lstrip(":")
    if env_tz in _TZ_BY_ID:
        return env_tz

    return "UTC"


def tz_entry(tz_id: str) -> TimeZoneEntry:
    if tz_id in _TZ_BY_ID:
        return _TZ_BY_ID[tz_id]
    return _make_entry(tz_id, _PRESET_MAP)


def safe_zoneinfo(tz_id: str) -> ZoneInfo:
    try:
        return ZoneInfo(tz_id)
    except Exception:
        return ZoneInfo("UTC")


def local_datetime(utc_now: datetime, tz_id: str) -> datetime:
    if utc_now.tzinfo is None:
        utc_now = utc_now.replace(tzinfo=timezone.utc)
    return utc_now.astimezone(safe_zoneinfo(tz_id))


def day_phase(utc_now: datetime, tz_id: str) -> DayPhase:
    hour = local_datetime(utc_now, tz_id).hour
    if 5 <= hour < 8:
        return DayPhase.DAWN
    if 8 <= hour < 17:
        return DayPhase.DAY
    if 17 <= hour < 20:
        return DayPhase.EVENING
    return DayPhase.NIGHT


def format_time(utc_now: datetime, tz_id: str, use_24h: bool, include_seconds: bool = True) -> str:
    dt = local_datetime(utc_now, tz_id)
    if use_24h:
        return dt.strftime("%H:%M:%S" if include_seconds else "%H:%M")
    fmt = "%I:%M:%S %p" if include_seconds else "%I:%M %p"
    out = dt.strftime(fmt)
    return out.lstrip("0") if out.startswith("0") else out


def format_date(utc_now: datetime, tz_id: str) -> str:
    return local_datetime(utc_now, tz_id).strftime("%a, %b %d").replace(" 0", " ")


def format_abbr(utc_now: datetime, tz_id: str) -> str:
    abbr = local_datetime(utc_now, tz_id).tzname()
    return abbr or format_utc_offset(utc_now, tz_id)


def format_utc_offset(utc_now: datetime, tz_id: str) -> str:
    offset = local_datetime(utc_now, tz_id).utcoffset()
    if offset is None:
        return "UTC+0"
    total_mins = int(offset.total_seconds() // 60)
    sign = "+" if total_mins >= 0 else "-"
    abs_mins = abs(total_mins)
    hours, mins = divmod(abs_mins, 60)
    return f"UTC{sign}{hours}" if mins == 0 else f"UTC{sign}{hours}:{mins:02d}"


def format_relative_to_system(utc_now: datetime, tz_id: str, system_tz_id: str | None = None) -> str:
    sys_tz = system_tz_id or get_system_timezone_id()
    target_off = local_datetime(utc_now, tz_id).utcoffset()
    sys_off = local_datetime(utc_now, sys_tz).utcoffset()
    if target_off is None or sys_off is None:
        return ""
    diff_mins = int((target_off - sys_off).total_seconds() // 60)
    if diff_mins == 0:
        return "Same as Ubuntu"
    sign = "+" if diff_mins > 0 else "-"
    hours, mins = divmod(abs(diff_mins), 60)
    return f"{sign}{hours}h vs Ubuntu" if mins == 0 else f"{sign}{hours}h {mins}m vs Ubuntu"
