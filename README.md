<div align="center">
  <img src="assets/icon.png" width="128" height="128" alt="ZoneShift App Icon" />
  <h1>ZoneShift</h1>
  <p><strong>Run individual macOS, Ubuntu/Linux &amp; Windows apps in different time zones — without touching your system clock or disabling SIP.</strong></p>

  <p>
    <a href="https://github.com/amir-taqavi/ZoneShift/releases/latest">
      <img src="https://img.shields.io/github/v/release/amir-taqavi/ZoneShift?style=flat-square&color=0a84ff&label=Download" alt="Latest Release" />
    </a>
    <img src="https://img.shields.io/badge/macOS-14%2B%20%7C%20Liquid%20Glass-111827?style=flat-square&logo=apple" alt="macOS 14+" />
    <img src="https://img.shields.io/badge/Ubuntu%20%2F%20Linux-.deb%20%7C%20Qt6%20Glass-E95420?style=flat-square&logo=ubuntu&logoColor=white" alt="Ubuntu Linux" />
    <img src="https://img.shields.io/badge/Windows-10%2F11%20x64%20%7C%20Mica%20Glass-0078D4?style=flat-square&logo=windows" alt="Windows 10/11" />
    <a href="https://github.com/amir-taqavi/ZoneShift/actions/workflows/build-ubuntu.yml">
      <img src="https://img.shields.io/github/actions/workflow/status/amir-taqavi/ZoneShift/build-ubuntu.yml?style=flat-square&label=Ubuntu%20CI" alt="Ubuntu CI" />
    </a>
    <a href="https://github.com/amir-taqavi/ZoneShift/actions/workflows/build-windows.yml">
      <img src="https://img.shields.io/github/actions/workflow/status/amir-taqavi/ZoneShift/build-windows.yml?style=flat-square&label=Windows%20CI" alt="Windows CI" />
    </a>
    <a href="LICENSE">
      <img src="https://img.shields.io/badge/License-MIT-22c55e?style=flat-square" alt="MIT License" />
    </a>
  </p>

  <br />
  <img src="assets/screenshot.png" width="820" alt="ZoneShift Liquid Glass Interface" />
</div>

---

## Why ZoneShift?

Working across time zones, managing international teams, or testing localized apps usually forces you to change your entire computer's clock — breaking calendars, logs, and timestamps everywhere else.

**ZoneShift** lets you assign a dedicated time zone to each app independently on **macOS**, **Ubuntu / Linux**, and **Windows**:
- Run **Telegram** on **US Eastern (`America/New_York`)**
- Run **Chrome**, **Firefox**, or **WhatsApp** on **Central Europe (`Europe/Berlin`)**
- Run **Calendar** or **Blender** on **Dubai (`Asia/Dubai`)** or **Tehran (`Asia/Tehran`)**
- Keep your **system clock completely untouched** — no `sudo`, no SIP disable.

---

## Features (macOS, Ubuntu/Linux & Windows)

- **Per-App Time Zone Isolation** — Assign any time zone (US, Europe, Dubai, Tehran, London, Tokyo, UTC, and all 440+ IANA / Windows zones) to any installed desktop app.
- **Modern Native Glass UI on Every OS**:
  - **macOS:** Native Apple **Liquid Glass** (`.glassEffect`, `GlassEffectContainer`, `.glass` / `.glassProminent`) on macOS 26+ with frosted-glass fallback on macOS 14 & 15.
  - **Ubuntu / Linux:** Modern **Dark Glassmorphism Qt6** UI supporting **APT (.deb), Snap, Flatpak (`--env=TZ=`), and AppImage** apps, with direct `/proc/<pid>/environ` detection and native Wayland + X11 widget dragging.
  - **Windows:** Modern **Windows 11 Dark Mica / Acrylic Glass** WPF UI (.NET 8 self-contained) + C++20 Win32 Hook DLL.
- **Live Analog & Digital World Clocks** — Analog dials with automatic day/night faces, sweeping orange second hands, and time-of-day sky indicators.
- **Menu Bar / System Tray Popover** — Control Center–style glass tiles for **Auto-Watch** and **Widget**, plus live clocks and 1-click Launch / Relaunch / Reset.
- **Interactive Desktop Glass Widget** — Translucent draggable glass widget that remembers its screen position, with **Pin to Desktop** or **Float on Top** layers and **Compact / Expanded** sizes.
- **Optional Auto-Watch Mode** — Automatically detects when a configured app is opened normally and relaunches it with its assigned time zone.
- **Safe 1-Click Reset & Zero-Out**:
  - **Per-App Reset**: Immediately restore any single app back to system time.
  - **Pause All & Restore Running Apps**: Disables overrides and relaunches shifted apps back to normal while keeping your saved list.
  - **Zero Out & Reset Everything**: Restores all running apps to system time and clears every rule back to a clean slate.
- **Built-in Live Verification Self-Test** — Verify time zone isolation side-by-side against your real system clock right inside Settings.

---

## Download & Install

Grab the latest release for your platform from [**GitHub Releases**](https://github.com/amir-taqavi/ZoneShift/releases/latest):

### macOS (`ZoneShift-macOS.zip` — Apple Silicon, macOS 14+)
1. Download and unzip **`ZoneShift-macOS.zip`**.
2. Drag **`ZoneShift.app`** into **`/Applications`**.
3. If macOS Gatekeeper warns on first launch (unsigned open-source build), open **System Settings → Privacy & Security → Open Anyway**, or run:
   ```bash
   xattr -cr /Applications/ZoneShift.app
   ```

### Ubuntu / Linux (`ZoneShift-Ubuntu-amd64.deb` or `ZoneShift-Linux-x86_64.tar.gz`)
- **Ubuntu / Debian (recommended `.deb`):**
  ```bash
  sudo apt install ./ZoneShift-Ubuntu-amd64.deb
  ```
  ZoneShift will appear right in your Ubuntu Applications menu (or run `zoneshift`).
- **Other Linux distros (portable `.tar.gz`):**
  ```bash
  tar -xzf ZoneShift-Linux-x86_64.tar.gz
  ./zoneshift/zoneshift
  ```
- **Or run directly from Python source:**
  ```bash
  cd linux && pip install -r requirements.txt && python3 -m zoneshift.main
  ```

### Windows (`ZoneShift-Windows-x64.zip` — Windows 10/11 64-bit)
1. Download and extract **`ZoneShift-Windows-x64.zip`** into a folder (keeping **`ZoneShift.exe`** and **`ZoneShiftHook.dll`** together) and run **`ZoneShift.exe`**.
2. **Antivirus / SmartScreen Note:** Because `ZoneShiftHook.dll` uses unsigned open-source user-mode Win32 API hooking ([MinHook](https://github.com/TsudaKageyu/minhook)), Windows Defender / SmartScreen may flag a false positive on first launch. All builds are transparently compiled from this repo via GitHub Actions.

---

## Build from Source

### macOS
```bash
git clone https://github.com/amir-taqavi/ZoneShift.git
cd ZoneShift
chmod +x Scripts/build_app.sh && ./Scripts/build_app.sh
open build/ZoneShift.app
```

### Ubuntu / Linux
```bash
git clone https://github.com/amir-taqavi/ZoneShift.git
cd ZoneShift
pip install -r linux/requirements.txt pyinstaller
chmod +x linux/scripts/build_ubuntu.sh && ./linux/scripts/build_ubuntu.sh
```

### Windows
```powershell
git clone https://github.com/amir-taqavi/ZoneShift.git
cd ZoneShift
.\windows\scripts\build_windows.ps1
```

---

## How It Works & Honest Platform Caveats

| Platform | Mechanism | Caveats |
|---|---|---|
| **macOS** | Per-process `TZ` environment variable via `NSWorkspace.OpenConfiguration` (plus optional Direct Executable launch & Apple Calendar Time Zone Support helper). No SIP disable required. | Apps read `TZ` at startup (must relaunch). Some tightly sandboxed Mac App Store apps or system daemons (`CalendarAgent`) still follow Mac system time. |
| **Ubuntu / Linux** | Native POSIX `TZ` env injection (plus automatic `--env=TZ=` for Flatpak sandboxes) and direct `/proc/<pid>/environ` detection across APT, Snap, Flatpak & AppImage. No `sudo` required. | Apps read `TZ` at startup (must relaunch). Strictly isolated Snap/Flatpak portals that read host D-Bus clock services may still display host time in system dialogs. |
| **Windows** | Launches target `.exe` with `ZoneShiftHook.dll` (MinHook) hooking `GetTimeZoneInformation`, `GetDynamicTimeZoneInformation`, `GetTimeZoneInformationForYear`, `GetLocalTime`, and `SystemTimeToTzSpecificLocalTime` inside the target process only — plus sets `TZ` env var (with optional `TZ`-only mode). | Unsigned DLL injection can trigger Windows Defender false positives. Sandboxed Microsoft Store (UWP) apps and elevated Admin apps may block user-mode hooks. |

---

## Contributing

Contributions, issues, and feature ideas are welcome! Feel free to open an issue or submit a Pull Request.

## License

Released under the [MIT License](LICENSE).
