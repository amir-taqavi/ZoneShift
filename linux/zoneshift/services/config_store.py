from __future__ import annotations

import json
import os
from pathlib import Path

from zoneshift.models import AppConfig


def get_config_dir() -> Path:
    xdg = os.environ.get("XDG_CONFIG_HOME")
    base = Path(xdg) if xdg else Path.home() / ".config"
    folder = base / "zoneshift"
    folder.mkdir(parents=True, exist_ok=True)
    return folder


def get_config_path() -> Path:
    return get_config_dir() / "config.json"


def load_config(path: Path | None = None) -> AppConfig:
    target = path or get_config_path()
    if not target.exists():
        return AppConfig()
    try:
        data = json.loads(target.read_text(encoding="utf-8"))
        if isinstance(data, dict):
            return AppConfig.from_dict(data)
    except Exception:
        pass
    return AppConfig()


def save_config(config: AppConfig, path: Path | None = None) -> None:
    target = path or get_config_path()
    target.parent.mkdir(parents=True, exist_ok=True)
    tmp = target.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(config.to_dict(), indent=2, sort_keys=True), encoding="utf-8")
    tmp.replace(target)
