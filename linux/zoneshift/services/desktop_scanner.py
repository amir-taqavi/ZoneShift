from __future__ import annotations

import configparser
from pathlib import Path
import re
import shlex

from zoneshift.models import InstalledApp

DESKTOP_DIRS: list[tuple[Path, str]] = [
    (Path("/usr/share/applications"), "APT / System"),
    (Path("/usr/local/share/applications"), "Local"),
    (Path("/var/lib/snapd/desktop/applications"), "Snap"),
    (Path("/var/lib/flatpak/exports/share/applications"), "Flatpak"),
    (Path.home() / ".local/share/flatpak/exports/share/applications", "Flatpak (User)"),
    (Path.home() / ".local/share/applications", "User"),
]

ICON_SEARCH_DIRS: list[Path] = [
    Path("/usr/share/icons/hicolor/256x256/apps"),
    Path("/usr/share/icons/hicolor/128x128/apps"),
    Path("/usr/share/icons/hicolor/64x64/apps"),
    Path("/usr/share/icons/hicolor/48x48/apps"),
    Path("/usr/share/icons/hicolor/scalable/apps"),
    Path("/usr/share/icons/Yaru/256x256/apps"),
    Path("/usr/share/icons/Yaru/48x48/apps"),
    Path("/usr/share/pixmaps"),
    Path("/var/lib/flatpak/exports/share/icons/hicolor/128x128/apps"),
    Path("/var/lib/flatpak/exports/share/icons/hicolor/scalable/apps"),
    Path.home() / ".local/share/icons/hicolor/128x128/apps",
]

_FIELD_CODE_RE = re.compile(r"%[fFuUdDnNickvm]")


def clean_exec_command(raw_exec: str) -> str:
    """Strip freedesktop %u/%F/... placeholders cleanly."""
    cleaned = _FIELD_CODE_RE.sub("", raw_exec).strip()
    try:
        tokens = shlex.split(cleaned)
        return shlex.join(tokens)
    except ValueError:
        return cleaned


def resolve_icon_path(icon_name: str) -> str:
    if not icon_name:
        return ""
    p = Path(icon_name)
    if p.is_absolute() and p.exists():
        return str(p)

    exts = (".png", ".svg", ".xpm")
    for directory in ICON_SEARCH_DIRS:
        if not directory.exists():
            continue
        for ext in exts:
            candidate = directory / f"{icon_name}{ext}"
            if candidate.exists():
                return str(candidate)
    return ""


def parse_desktop_file(file_path: Path, source: str = "System") -> InstalledApp | None:
    parser = configparser.ConfigParser(interpolation=None, strict=False)
    try:
        parser.read(file_path, encoding="utf-8")
    except Exception:
        return None

    if "Desktop Entry" not in parser:
        return None

    entry = parser["Desktop Entry"]
    if entry.get("Type", "").strip() != "Application":
        return None
    if entry.get("NoDisplay", "false").strip().lower() == "true":
        return None
    if entry.get("Hidden", "false").strip().lower() == "true":
        return None

    name = entry.get("Name", "").strip()
    raw_exec = entry.get("Exec", "").strip()
    if not name or not raw_exec:
        return None
    if name.lower() == "zoneshift":
        return None

    cleaned_exec = clean_exec_command(raw_exec)
    if not cleaned_exec:
        return None

    icon_name = entry.get("Icon", "").strip()
    icon_path = resolve_icon_path(icon_name)
    is_flatpak = "flatpak run" in cleaned_exec or "Flatpak" in source
    is_snap = "/snap/" in cleaned_exec or "snap run" in cleaned_exec or source == "Snap"

    return InstalledApp(
        name=name,
        exec_cmd=cleaned_exec,
        desktop_id=file_path.stem,
        icon_name=icon_name,
        icon_path=icon_path,
        source=source,
        is_flatpak=is_flatpak,
        is_snap=is_snap,
    )


def scan_installed_apps(extra_dirs: list[tuple[Path, str]] | None = None) -> list[InstalledApp]:
    seen_ids: set[str] = set()
    seen_names: set[str] = set()
    apps: list[InstalledApp] = []

    dirs = extra_dirs if extra_dirs is not None else DESKTOP_DIRS
    for root, source in dirs:
        if not root.exists():
            continue
        try:
            files = sorted(root.glob("*.desktop"))
        except OSError:
            continue
        for desktop_file in files:
            app = parse_desktop_file(desktop_file, source=source)
            if not app:
                continue
            key = app.desktop_id.lower()
            name_key = app.name.lower()
            if key in seen_ids or name_key in seen_names:
                continue
            seen_ids.add(key)
            seen_names.add(name_key)
            apps.append(app)

    apps.sort(key=lambda a: a.name.lower())
    return apps
