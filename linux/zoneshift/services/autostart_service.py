from __future__ import annotations

from pathlib import Path
import shutil
import sys


def get_autostart_file() -> Path:
    folder = Path.home() / ".config/autostart"
    folder.mkdir(parents=True, exist_ok=True)
    return folder / "zoneshift.desktop"


def is_autostart_enabled() -> bool:
    return get_autostart_file().exists()


def set_autostart_enabled(enabled: bool) -> bool:
    desktop_file = get_autostart_file()
    try:
        if enabled:
            exe = shutil.which("zoneshift")
            if exe:
                exec_line = exe
            elif getattr(sys, "frozen", False):
                exec_line = f'"{sys.executable}"'
            else:
                exec_line = f'"{sys.executable}" -m zoneshift.main'

            content = (
                "[Desktop Entry]\n"
                "Type=Application\n"
                "Name=ZoneShift\n"
                "Comment=Per-App Time Zones for Ubuntu & Linux\n"
                f"Exec={exec_line}\n"
                "Icon=zoneshift\n"
                "Terminal=false\n"
                "X-GNOME-Autostart-enabled=true\n"
            )
            desktop_file.write_text(content, encoding="utf-8")
        else:
            if desktop_file.exists():
                desktop_file.unlink()
        return True
    except OSError:
        return False
