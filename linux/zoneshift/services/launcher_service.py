from __future__ import annotations

from dataclasses import dataclass
from enum import Enum
import os
from pathlib import Path
import shlex
import signal
import subprocess
import time

from zoneshift.models import AppConfig, AppRule, InstalledApp, tz_entry
from zoneshift.services.config_store import load_config, save_config
from zoneshift.services.desktop_scanner import scan_installed_apps


class RuleRuntimeKind(str, Enum):
    NOT_RUNNING = "not_running"
    RUNNING_UNMANAGED = "running_unmanaged"
    RUNNING_SHIFTED = "running_shifted"
    NEEDS_RELAUNCH = "needs_relaunch"
    NEEDS_RESTORE = "needs_restore"
    TRANSITIONING = "transitioning"


@dataclass(frozen=True)
class RuleRuntimeState:
    kind: RuleRuntimeKind
    label: str
    active_tz: str | None = None

    @property
    def is_running(self) -> bool:
        return self.kind != RuleRuntimeKind.NOT_RUNNING

    @property
    def is_shifted(self) -> bool:
        return self.kind in (
            RuleRuntimeKind.RUNNING_SHIFTED,
            RuleRuntimeKind.NEEDS_RELAUNCH,
            RuleRuntimeKind.NEEDS_RESTORE,
        )


def build_launch_command(exec_cmd: str, tz_id: str | None, is_flatpak: bool = False) -> list[str]:
    """Build argv for launching an app with optional Flatpak --env=TZ injection."""
    tokens = shlex.split(exec_cmd)
    if not tokens:
        return []

    # Strip leading `env` assignments if they contain TZ
    if tokens[0] == "env":
        cleaned = [tokens[0]]
        for tok in tokens[1:]:
            if tok.startswith("TZ="):
                continue
            cleaned.append(tok)
        tokens = cleaned

    if is_flatpak or (len(tokens) >= 2 and Path(tokens[0]).name == "flatpak" and tokens[1] == "run"):
        # Remove any existing --env=TZ=... flags
        filtered = [t for t in tokens if not t.startswith("--env=TZ=")]
        if tz_id:
            try:
                run_idx = filtered.index("run")
                filtered.insert(run_idx + 1, f"--env=TZ={tz_id}")
            except ValueError:
                pass
        return filtered

    return tokens


def extract_process_match_tokens(rule: AppRule) -> list[str]:
    """Identify binary/app tokens used to locate running Linux processes in /proc."""
    candidates: list[str] = []
    try:
        tokens = shlex.split(rule.exec_cmd)
    except ValueError:
        tokens = rule.exec_cmd.split()

    ignored = {"env", "flatpak", "run", "snap", "sh", "bash", "dbus-launch", "gtk-launch"}
    for tok in tokens:
        if tok.startswith("-") or "=" in tok:
            continue
        base = Path(tok).name.lower()
        if base and base not in ignored:
            candidates.append(base)
            break

    if rule.desktop_id:
        did = rule.desktop_id.lower()
        candidates.append(did)
        if "." in did:
            candidates.append(did.split(".")[-1])
        if "_" in did:
            candidates.append(did.split("_")[-1])

    # Deduplicate preserving order
    out: list[str] = []
    for c in candidates:
        if c and len(c) >= 3 and c not in out:
            out.append(c)
    return out


def read_proc_tz(pid: int) -> str | None:
    """Inspect /proc/<pid>/environ to detect active TZ for user-owned processes."""
    try:
        raw = Path(f"/proc/{pid}/environ").read_bytes()
    except OSError:
        return None
    for entry in raw.split(b"\x00"):
        if entry.startswith(b"TZ="):
            val = entry[3:].decode("utf-8", errors="ignore").lstrip(":").strip()
            return val or None
    return None


def find_matching_pids(rule: AppRule) -> list[int]:
    """Find running user-owned PIDs matching the configured app."""
    tokens = extract_process_match_tokens(rule)
    if not tokens:
        return []

    my_pid = os.getpid()
    my_uid = os.getuid()
    proc_root = Path("/proc")
    if not proc_root.exists():
        return []

    matched: list[int] = []
    for entry in proc_root.iterdir():
        if not entry.name.isdigit():
            continue
        pid = int(entry.name)
        if pid == my_pid:
            continue
        try:
            if entry.stat().st_uid != my_uid:
                continue
            cmdline_raw = (entry / "cmdline").read_bytes()
            if not cmdline_raw:
                continue
            parts = [p.decode("utf-8", errors="ignore") for p in cmdline_raw.split(b"\x00") if p]
            if not parts:
                continue
            exe_name = Path(parts[0]).name.lower()
            full_cmd = " ".join(parts).lower()
            if "zoneshift" in full_cmd:
                continue

            if any(exe_name == tok or exe_name.startswith(tok) or f"/{tok}" in full_cmd for tok in tokens):
                matched.append(pid)
        except OSError:
            continue

    return matched


def run_tz_self_test(target_tz: str) -> tuple[str, str]:
    """Run /usr/bin/date (or python datetime fallback) without TZ vs with TZ."""
    fmt = "+%Y-%m-%d %H:%M:%S %Z (%z)"

    def _run(tz: str | None) -> str:
        env = dict(os.environ)
        if tz:
            env["TZ"] = tz
        else:
            env.pop("TZ", None)
        try:
            out = subprocess.check_output(["date", fmt], env=env, text=True, timeout=4)
            return out.strip()
        except Exception as exc:
            return f"Error: {exc}"

    return _run(None), _run(target_tz)


class ZoneShiftLinuxStore:
    def __init__(self) -> None:
        self.config: AppConfig = load_config()
        self.installed_apps: list[InstalledApp] = scan_installed_apps()
        self.states: dict[str, RuleRuntimeState] = {}
        self.banner_message: str | None = None
        self.banner_is_error: bool = False

        self._managed_pids: dict[str, tuple[set[int], str]] = {}
        self._in_flight: set[str] = set()
        self._cooldown_until: dict[str, float] = {}
        self._listeners: list = []
        self._widget_listeners: list = []

        self.refresh_states()

    def subscribe(self, callback) -> None:
        self._listeners.append(callback)

    def subscribe_widget(self, callback) -> None:
        self._widget_listeners.append(callback)

    def _notify(self, widget: bool = False) -> None:
        for cb in list(self._listeners):
            try:
                cb()
            except Exception:
                pass
        if widget:
            for cb in list(self._widget_listeners):
                try:
                    cb()
                except Exception:
                    pass

    def save(self, notify_widget: bool = False) -> None:
        save_config(self.config)
        self.refresh_states()
        self._notify(widget=notify_widget)

    def rescan_apps(self) -> None:
        self.installed_apps = scan_installed_apps()
        self._notify()

    def add_rule(self, app: InstalledApp, tz_id: str) -> None:
        for rule in self.config.rules:
            if rule.desktop_id == app.desktop_id and rule.exec_cmd == app.exec_cmd:
                rule.time_zone_id = tz_id
                rule.is_enabled = True
                self.show_banner(f"Updated {app.name} to {tz_entry(tz_id).display_label}.")
                self.save(notify_widget=True)
                return

        self.config.rules.append(
            AppRule(
                app_name=app.name,
                exec_cmd=app.exec_cmd,
                desktop_id=app.desktop_id,
                time_zone_id=tz_id,
                icon_path=app.icon_path,
                is_enabled=True,
                auto_watch=True,
                is_flatpak=app.is_flatpak,
            )
        )
        self.show_banner(f"Added {app.name} ({tz_entry(tz_id).city}). Click Launch or Relaunch to apply.")
        self.save(notify_widget=True)

    def remove_rule(self, rule: AppRule) -> None:
        self.config.rules = [r for r in self.config.rules if r.id != rule.id]
        self.states.pop(rule.id, None)
        self._managed_pids.pop(rule.id, None)
        self.show_banner(f"Removed {rule.app_name}.")
        self.save(notify_widget=True)

    def update_timezone(self, rule_id: str, tz_id: str) -> None:
        for r in self.config.rules:
            if r.id == rule_id:
                r.time_zone_id = tz_id
                r.is_enabled = True
                break
        self.save(notify_widget=True)

    def set_enabled(self, rule_id: str, enabled: bool) -> None:
        for r in self.config.rules:
            if r.id == rule_id:
                r.is_enabled = enabled
                break
        self.save(notify_widget=True)

    def set_auto_watch(self, rule_id: str, enabled: bool) -> None:
        for r in self.config.rules:
            if r.id == rule_id:
                r.auto_watch = enabled
                break
        self.save()

    def state_for(self, rule: AppRule) -> RuleRuntimeState:
        return self.states.get(rule.id, RuleRuntimeState(RuleRuntimeKind.NOT_RUNNING, "Not Running"))

    @property
    def active_shifted_count(self) -> int:
        return sum(1 for r in self.config.rules if self.state_for(r).is_shifted)

    @property
    def has_any_enabled_rule(self) -> bool:
        return any(r.is_enabled for r in self.config.rules)

    def _terminate_pids(self, pids: list[int], timeout_sec: float = 4.0) -> None:
        for pid in pids:
            try:
                os.kill(pid, signal.SIGTERM)
            except OSError:
                pass

        deadline = time.monotonic() + timeout_sec
        while time.monotonic() < deadline:
            alive = [pid for pid in pids if Path(f"/proc/{pid}").exists()]
            if not alive:
                return
            time.sleep(0.1)

        for pid in pids:
            if Path(f"/proc/{pid}").exists():
                try:
                    os.kill(pid, signal.SIGKILL)
                except OSError:
                    pass

    def _spawn(self, rule: AppRule, tz_id: str | None) -> int:
        argv = build_launch_command(rule.exec_cmd, tz_id=tz_id, is_flatpak=rule.is_flatpak)
        if not argv:
            raise ValueError(f"Empty command for {rule.app_name}")

        env = dict(os.environ)
        if tz_id:
            env["TZ"] = tz_id
        else:
            env.pop("TZ", None)

        proc = subprocess.Popen(
            argv,
            env=env,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
        return proc.pid

    def launch_or_relaunch(self, rule: AppRule) -> None:
        if not rule.is_enabled:
            rule.is_enabled = True
            save_config(self.config)

        self._in_flight.add(rule.id)
        self._cooldown_until[rule.id] = time.monotonic() + 10.0
        self.states[rule.id] = RuleRuntimeState(RuleRuntimeKind.TRANSITIONING, "Relaunching...")
        self._notify()

        try:
            running = find_matching_pids(rule)
            if running:
                self._terminate_pids(running)
                time.sleep(0.3)

            pid = self._spawn(rule, tz_id=rule.time_zone_id)
            self._managed_pids[rule.id] = ({pid}, rule.time_zone_id)
            self.show_banner(f"{rule.app_name} launched with {tz_entry(rule.time_zone_id).display_label}.")
        except Exception as exc:
            self.show_banner(f"Failed to launch {rule.app_name}: {exc}", is_error=True)
        finally:
            self._in_flight.discard(rule.id)
            self._cooldown_until[rule.id] = time.monotonic() + 8.0
            self.refresh_states()
            self._notify(widget=True)

    def restore_to_system_time(self, rule: AppRule, disable_rule: bool = True) -> None:
        if disable_rule:
            rule.is_enabled = False
            save_config(self.config)

        running = find_matching_pids(rule)
        if not running:
            self._managed_pids.pop(rule.id, None)
            self.refresh_states()
            self.show_banner(f"{rule.app_name} reset to Ubuntu system time.")
            self._notify(widget=True)
            return

        self._in_flight.add(rule.id)
        self._cooldown_until[rule.id] = time.monotonic() + 10.0
        self.states[rule.id] = RuleRuntimeState(RuleRuntimeKind.TRANSITIONING, "Restoring Ubuntu Time...")
        self._notify()

        try:
            self._terminate_pids(running)
            self._managed_pids.pop(rule.id, None)
            time.sleep(0.3)
            self._spawn(rule, tz_id=None)
            self.show_banner(f"{rule.app_name} restored to Ubuntu system time.")
        except Exception as exc:
            self.show_banner(f"Error restoring {rule.app_name}: {exc}", is_error=True)
        finally:
            self._in_flight.discard(rule.id)
            self._cooldown_until[rule.id] = time.monotonic() + 8.0
            self.refresh_states()
            self._notify(widget=True)

    def pause_and_restore_all(self) -> None:
        self.config.global_auto_watch = False
        for rule in self.config.rules:
            rule.is_enabled = False
        save_config(self.config)

        shifted = [r for r in self.config.rules if self.state_for(r).is_shifted]
        for rule in shifted:
            self.restore_to_system_time(rule, disable_rule=True)

        self._managed_pids.clear()
        self.refresh_states()
        if shifted:
            self.show_banner(f"Paused all overrides and restored {len(shifted)} running app(s) to Ubuntu time.")
        else:
            self.show_banner("Paused all overrides and disabled Auto-Watch.")
        self._notify(widget=True)

    def reset_everything_to_factory(self) -> None:
        self.pause_and_restore_all()
        self.config.rules.clear()
        self.states.clear()
        save_config(self.config)
        self.show_banner("Zero-out complete: all rules cleared and apps restored to Ubuntu system time.")
        self._notify(widget=True)

    def monitor_tick(self) -> None:
        self.refresh_states()
        now = time.monotonic()

        if self.config.global_auto_watch:
            for rule in list(self.config.rules):
                if not rule.is_enabled or not rule.auto_watch:
                    continue
                if rule.id in self._in_flight:
                    continue
                if now < self._cooldown_until.get(rule.id, 0.0):
                    continue
                if self.state_for(rule).kind == RuleRuntimeKind.RUNNING_UNMANAGED:
                    self.launch_or_relaunch(rule)
        self._notify()

    def refresh_states(self) -> None:
        for rule in self.config.rules:
            if rule.id in self._in_flight:
                continue

            pids = find_matching_pids(rule)
            if not pids:
                self._managed_pids.pop(rule.id, None)
                self.states[rule.id] = RuleRuntimeState(RuleRuntimeKind.NOT_RUNNING, "Not Running")
                continue

            # Detect active TZ directly from /proc/<pid>/environ (even across restarts!)
            detected_tz: str | None = None
            for pid in pids:
                tz_val = read_proc_tz(pid)
                if tz_val:
                    detected_tz = tz_val
                    break

            if not detected_tz and rule.id in self._managed_pids:
                tracked_pids, tracked_tz = self._managed_pids[rule.id]
                if any(p in tracked_pids for p in pids):
                    detected_tz = tracked_tz

            if detected_tz:
                short_city = tz_entry(detected_tz).city
                if not rule.is_enabled:
                    self.states[rule.id] = RuleRuntimeState(
                        RuleRuntimeKind.NEEDS_RESTORE,
                        f"Still on {short_city} · Reset",
                        active_tz=detected_tz,
                    )
                elif detected_tz != rule.time_zone_id:
                    target_city = tz_entry(rule.time_zone_id).city
                    self.states[rule.id] = RuleRuntimeState(
                        RuleRuntimeKind.NEEDS_RELAUNCH,
                        f"Relaunch ({short_city} → {target_city})",
                        active_tz=detected_tz,
                    )
                else:
                    self.states[rule.id] = RuleRuntimeState(
                        RuleRuntimeKind.RUNNING_SHIFTED,
                        f"Active · {short_city}",
                        active_tz=detected_tz,
                    )
            else:
                self._managed_pids.pop(rule.id, None)
                self.states[rule.id] = RuleRuntimeState(
                    RuleRuntimeKind.RUNNING_UNMANAGED,
                    "Running (Ubuntu Time)",
                )

    def show_banner(self, message: str, is_error: bool = False) -> None:
        self.banner_message = message
        self.banner_is_error = is_error
        self._notify()

    def dismiss_banner(self) -> None:
        self.banner_message = None
        self.banner_is_error = False
        self._notify()
