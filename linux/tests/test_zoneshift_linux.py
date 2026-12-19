from __future__ import annotations

import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

# Ensure linux/ is on sys.path
LINUX_ROOT = Path(__file__).resolve().parents[1]
if str(LINUX_ROOT) not in sys.path:
    sys.path.insert(0, str(LINUX_ROOT))

from zoneshift.models import AppConfig, AppRule
from zoneshift.services.config_store import load_config, save_config
from zoneshift.services.desktop_scanner import clean_exec_command, parse_desktop_file
from zoneshift.services.launcher_service import build_launch_command, read_proc_tz, run_tz_self_test


class ZoneShiftLinuxTests(unittest.TestCase):
    def test_tz_isolation_multiple_regions(self) -> None:
        sys_out, ny_out = run_tz_self_test("America/New_York")
        _, eu_out = run_tz_self_test("Europe/Berlin")
        _, ir_out = run_tz_self_test("Asia/Tehran")
        _, ae_out = run_tz_self_test("Asia/Dubai")

        self.assertTrue(sys_out and not sys_out.startswith("Error"))
        self.assertRegex(ny_out, r"(EST|EDT) \(-0[45]00\)")
        self.assertRegex(eu_out, r"(CET|CEST) \(\+0[12]00\)")
        self.assertIn("+0330", ir_out)
        self.assertIn("+0400", ae_out)

    def test_flatpak_and_standard_command_building(self) -> None:
        fp_cmd = build_launch_command(
            "/usr/bin/flatpak run --branch=stable org.telegram.desktop",
            tz_id="America/New_York",
            is_flatpak=True,
        )
        self.assertEqual(
            fp_cmd,
            ["/usr/bin/flatpak", "run", "--env=TZ=America/New_York", "--branch=stable", "org.telegram.desktop"],
        )

        # Restoring Flatpak to system time strips any previous --env=TZ=...
        fp_reset = build_launch_command(
            "/usr/bin/flatpak run --env=TZ=Europe/Berlin org.telegram.desktop",
            tz_id=None,
            is_flatpak=True,
        )
        self.assertEqual(fp_reset, ["/usr/bin/flatpak", "run", "org.telegram.desktop"])

        std_cmd = build_launch_command("/usr/bin/google-chrome-stable", tz_id="Europe/Berlin")
        self.assertEqual(std_cmd, ["/usr/bin/google-chrome-stable"])

    def test_desktop_file_parsing(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            desktop_path = Path(tmp) / "org.telegram.desktop.desktop"
            desktop_path.write_text(
                "[Desktop Entry]\n"
                "Type=Application\n"
                "Name=Telegram Desktop\n"
                "Exec=/usr/bin/telegram-desktop -- %u\n"
                "Icon=telegram\n",
                encoding="utf-8",
            )
            app = parse_desktop_file(desktop_path, source="APT / System")
            self.assertIsNotNone(app)
            assert app is not None
            self.assertEqual(app.name, "Telegram Desktop")
            self.assertEqual(app.exec_cmd, "/usr/bin/telegram-desktop --")
            self.assertEqual(clean_exec_command("/usr/bin/chrome %U"), "/usr/bin/chrome")

            hidden_path = Path(tmp) / "hidden.desktop"
            hidden_path.write_text(
                "[Desktop Entry]\nType=Application\nName=Hidden\nExec=/bin/true\nNoDisplay=true\n",
                encoding="utf-8",
            )
            self.assertIsNone(parse_desktop_file(hidden_path))

    def test_config_roundtrip(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cfg_path = Path(tmp) / "config.json"
            cfg = AppConfig(
                rules=[
                    AppRule(
                        app_name="Telegram",
                        exec_cmd="/usr/bin/telegram-desktop",
                        desktop_id="telegram",
                        time_zone_id="America/New_York",
                    )
                ],
                global_auto_watch=True,
                show_desktop_widget=True,
                use_24_hour_clock=True,
            )
            save_config(cfg, cfg_path)
            loaded = load_config(cfg_path)
            self.assertEqual(len(loaded.rules), 1)
            self.assertEqual(loaded.rules[0].time_zone_id, "America/New_York")
            self.assertTrue(loaded.global_auto_watch)
            self.assertTrue(loaded.show_desktop_widget)
            self.assertTrue(loaded.use_24_hour_clock)

    def test_proc_environ_detection_on_linux(self) -> None:
        if not Path("/proc").exists():
            self.skipTest("/proc not available on non-Linux host")

        env = dict(os.environ)
        env["TZ"] = "Asia/Dubai"
        proc = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(5)"], env=env)
        try:
            import time
            detected = None
            for _ in range(30):
                detected = read_proc_tz(proc.pid)
                if detected == "Asia/Dubai":
                    break
                time.sleep(0.05)
            self.assertEqual(detected, "Asia/Dubai")
        finally:
            proc.terminate()
            proc.wait(timeout=3)

    def test_qt_ui_offscreen_smoke(self) -> None:
        os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
        from PyQt6.QtWidgets import QApplication
        from zoneshift.services.launcher_service import ZoneShiftLinuxStore
        from zoneshift.ui.desktop_widget import DesktopWidgetWindow
        from zoneshift.ui.main_window import MainWindow
        from zoneshift.ui.settings_dialog import SettingsDialog
        from zoneshift.ui.tray_popover import TrayPopoverWindow
        from zoneshift.ui.tz_picker_dialog import TimeZonePickerDialog

        app = QApplication.instance() or QApplication([])
        store = ZoneShiftLinuxStore()
        main_win = MainWindow(store)
        widget_win = DesktopWidgetWindow(store, lambda: None)
        tray_win = TrayPopoverWindow(store, lambda: None, lambda: None)
        settings_dlg = SettingsDialog(store)
        tz_dlg = TimeZonePickerDialog("Test TZ", "America/New_York", True)

        self.assertIsNotNone(main_win)
        self.assertIsNotNone(widget_win)
        self.assertIsNotNone(tray_win)
        self.assertIsNotNone(settings_dlg)
        self.assertIsNotNone(tz_dlg)
        app.processEvents()


if __name__ == "__main__":
    unittest.main()
