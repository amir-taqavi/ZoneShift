<div align="center">
  <img src="assets/icon.png" width="128" height="128" alt="ZoneShift App Icon" />
  <h1>ZoneShift</h1>
  <p><strong>Run individual macOS apps in different time zones — without touching your Mac's system clock or disabling SIP.</strong></p>

  <p>
    <a href="https://github.com/amir-taqavi/ZoneShift/releases/latest">
      <img src="https://img.shields.io/github/v/release/amir-taqavi/ZoneShift?style=flat-square&color=0a84ff&label=Download" alt="Latest Release" />
    </a>
    <img src="https://img.shields.io/badge/macOS-14%2B%20%7C%20Liquid%20Glass%20(26%2B)-111827?style=flat-square&logo=apple" alt="macOS 14+" />
    <img src="https://img.shields.io/badge/Swift-6%20%7C%20SwiftUI-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6" />
    <img src="https://img.shields.io/badge/Apple%20Silicon-arm64-2563eb?style=flat-square" alt="Apple Silicon" />
    <a href="LICENSE">
      <img src="https://img.shields.io/badge/License-MIT-22c55e?style=flat-square" alt="MIT License" />
    </a>
  </p>

  <br />
  <img src="assets/screenshot.png" width="820" alt="ZoneShift macOS Liquid Glass Interface" />
</div>

---

## Why ZoneShift?

Working across time zones, managing international teams, or testing localized apps usually forces you to change your entire Mac's clock — breaking calendars, logs, and timestamps everywhere else.

**ZoneShift** lets you assign a dedicated IANA time zone to each macOS app independently:
- Run **Telegram** on **US Eastern (`America/New_York`)**
- Run **Chrome** or **WhatsApp** on **Central Europe (`Europe/Berlin`)**
- Run **Calendar** on **Dubai (`Asia/Dubai`)** or **Tehran (`Asia/Tehran`)**
- Keep your **Mac's real system clock completely untouched** — no `sudo`, no SIP disable, no system hacks.

---

## Features

- **Per-App Time Zone Isolation** — Assign any of the 440+ IANA time zones to any installed macOS app (`.app` scanner + custom bundle browser).
- **Native Apple Liquid Glass UI** — Built with macOS 26 **Liquid Glass** (`.glassEffect`, `GlassEffectContainer`, `.glass` / `.glassProminent` buttons), with a graceful frosted-glass fallback on macOS 14 & 15.
- **Live Analog & Digital World Clocks** — Apple Clock–inspired analog dials with automatic day/night faces, sweeping orange second hands, and time-of-day sky indicators (Dawn, Day, Evening, Night).
- **Menu Bar Control Center** — Control Center–style glass tiles for **Auto-Watch** and **Widget**, plus live clocks and 1-click Launch / Relaunch / Reset.
- **Interactive Desktop Glass Widget** — Translucent draggable glass widget that remembers its screen position, with **Pin to Desktop** or **Float on Top** layers and **Compact / Expanded** sizes.
- **Optional Auto-Watch Mode** — Automatically detects when you open a configured app normally (from Dock or Spotlight) and gracefully relaunches it with its assigned time zone (with loop protection and safe unsaved-work handling).
- **Safe 1-Click Reset & Zero-Out**:
  - **Per-App Reset**: Immediately restore any single app back to Mac system time.
  - **Pause All & Restore Running Apps**: Disables overrides and relaunches shifted apps back to normal while keeping your saved list.
  - **Zero Out & Reset Everything**: Restores all running apps to Mac time and clears every rule back to a clean slate.
- **Apple Calendar Helper** — Optional one-click toggle for Apple Calendar's built-in `TimeZone support` preference.
- **Built-in Diagnostics Self-Test** — Verify `TZ` isolation side-by-side against your Mac's real system clock right inside Settings.

---

## Download & Install

1. Download **`ZoneShift-macOS.zip`** from the [**Latest Release**](https://github.com/amir-taqavi/ZoneShift/releases/latest).
2. Unzip it and drag **`ZoneShift.app`** into your **`/Applications`** folder.
3. Open **ZoneShift** from Applications or Spotlight.

> **First-Launch macOS Gatekeeper Note:**  
> ZoneShift is open-source and currently ad-hoc signed (not notarized with a paid Apple Developer ID). If macOS warns that the app is from an unidentified developer on first open, go to **System Settings → Privacy & Security → Open Anyway**, or run:
> ```bash
> xattr -cr /Applications/ZoneShift.app
> ```

---

## Build from Source

Requires **macOS 14+** (Apple Silicon) and **Swift 6 / Xcode Command Line Tools** (macOS 26 SDK recommended for native Liquid Glass APIs).

```bash
git clone https://github.com/amir-taqavi/ZoneShift.git
cd ZoneShift
chmod +x Scripts/build_app.sh
./Scripts/build_app.sh
open build/ZoneShift.app
```

The build script compiles the release binary, generates the Retina `AppIcon.icns`, assembles `build/ZoneShift.app`, ad-hoc signs it, and packages `build/ZoneShift-macOS.zip`.

---

## How It Works (Under the Hood)

macOS POSIX APIs, Foundation (`TimeZone.current` / `DateFormatter`), Chromium/V8 (`Intl.DateTimeFormat`, `new Date()`), and Electron apps respect the per-process **`TZ`** environment variable at process startup.

ZoneShift launches (or gracefully relaunches) target apps via:
1. **Standard macOS Launch** (`NSWorkspace.shared.openApplication` with `configuration.environment = ["TZ": "<IANA_ID>"]`), preserving normal Dock/LaunchServices integration.
2. **Direct Executable Launch** (optional per-app fallback in the `•••` menu), spawning the bundle's `CFBundleExecutable` directly with `TZ` injected.

### Honest macOS Caveats
- **Startup-time binding:** Apps read `TZ` when launched, so an already-running app must be relaunched to pick up a new time zone.
- **Strictly sandboxed App Store apps & system daemons:** Some tightly sandboxed Mac App Store apps or system background agents (such as `CalendarAgent` notifications for Apple Calendar) may still follow the system-wide time zone.
- **Time zone shift, not arbitrary fake dates:** ZoneShift shifts an app's *time zone* (without disabling SIP), rather than spoofing arbitrary dates/minutes via `DYLD_INSERT_LIBRARIES`.

---

## Contributing

Contributions, issues, and feature ideas are welcome! Feel free to open an issue or submit a Pull Request.

## License

Released under the [MIT License](LICENSE).
