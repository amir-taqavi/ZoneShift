import Foundation

enum LaunchMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case workspace = "workspace"
    case directBinary = "directBinary"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .workspace:
            return "Standard macOS Launch"
        case .directBinary:
            return "Direct Executable Launch"
        }
    }

    var description: String {
        switch self {
        case .workspace:
            return "Uses macOS LaunchServices with TZ environment injection (recommended for most apps)."
        case .directBinary:
            return "Launches the app's inner binary directly with TZ set. Useful fallback if an app ignores LaunchServices env."
        }
    }
}

struct AppRule: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var bundleIdentifier: String
    var appName: String
    var appPath: String
    var timeZoneIdentifier: String
    var isEnabled: Bool
    var autoWatch: Bool
    var launchMode: LaunchMode

    init(
        id: UUID = UUID(),
        bundleIdentifier: String,
        appName: String,
        appPath: String,
        timeZoneIdentifier: String,
        isEnabled: Bool = true,
        autoWatch: Bool = true,
        launchMode: LaunchMode = .workspace
    ) {
        self.id = id
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.appPath = appPath
        self.timeZoneIdentifier = timeZoneIdentifier
        self.isEnabled = isEnabled
        self.autoWatch = autoWatch
        self.launchMode = launchMode
    }

    var timeZone: TimeZone {
        TimeZone(identifier: timeZoneIdentifier) ?? .current
    }

    var appURL: URL {
        URL(fileURLWithPath: appPath)
    }

    var isAppleCalendar: Bool {
        bundleIdentifier == "com.apple.iCal"
    }

    var isChromiumBrowser: Bool {
        let chromiumIDs: Set<String> = [
            "com.google.Chrome",
            "com.google.Chrome.beta",
            "com.google.Chrome.canary",
            "com.brave.Browser",
            "company.thebrowser.Browser",
            "com.microsoft.edgemac",
            "com.vivaldi.Vivaldi",
            "com.operasoftware.Opera"
        ]
        return chromiumIDs.contains(bundleIdentifier)
    }
}

enum WidgetPinMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case desktop = "desktop"
    case floating = "floating"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .desktop: return "Desktop"
        case .floating: return "Float on Top"
        }
    }
}

enum WidgetSizeMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case compact = "compact"
    case expanded = "expanded"

    var id: String { rawValue }
}

struct AppConfig: Codable, Equatable, Sendable {
    var rules: [AppRule]
    var globalAutoWatch: Bool
    var showDesktopWidget: Bool
    var widgetPinMode: WidgetPinMode
    var widgetSizeMode: WidgetSizeMode
    var widgetOriginX: Double?
    var widgetOriginY: Double?
    var use24HourClock: Bool
    var calendarTimeZoneSupportToggledByApp: Bool

    static let `default` = AppConfig(
        rules: [],
        globalAutoWatch: false,
        showDesktopWidget: false,
        widgetPinMode: .desktop,
        widgetSizeMode: .expanded,
        widgetOriginX: nil,
        widgetOriginY: nil,
        use24HourClock: false,
        calendarTimeZoneSupportToggledByApp: false
    )
}
