import AppKit
import Combine
import Foundation

enum RuleRuntimeState: Equatable {
    case notRunning
    case runningUnmanaged
    case runningShifted(activeTimeZoneID: String)
    case needsRelaunch(activeTimeZoneID: String, targetTimeZoneID: String)
    case needsRestore(activeTimeZoneID: String)
    case transitioning(String)

    var label: String {
        switch self {
        case .notRunning:
            return "Not Running"
        case .runningUnmanaged:
            return "Running (Mac Time)"
        case .runningShifted(let tz):
            return "Active · \(TimeZoneEntry.abbreviation(for: tz))"
        case .needsRelaunch(let active, let target):
            return "Relaunch Needed (\(TimeZoneEntry.abbreviation(for: active)) → \(TimeZoneEntry.abbreviation(for: target)))"
        case .needsRestore(let active):
            return "Still on \(TimeZoneEntry.abbreviation(for: active)) · Reset"
        case .transitioning(let message):
            return message
        }
    }

    var isRunning: Bool {
        switch self {
        case .notRunning: return false
        default: return true
        }
    }

    var isShifted: Bool {
        switch self {
        case .runningShifted, .needsRelaunch, .needsRestore:
            return true
        default:
            return false
        }
    }
}

struct ManagedProcessInfo: Equatable {
    let pid: pid_t
    let timeZoneID: String
    let launchedAt: Date
}

struct ForceQuitRequest: Identifiable {
    let id = UUID()
    let rule: AppRule
    let restoreSystemTime: Bool
}

@MainActor
final class ZoneShiftStore: ObservableObject {
    @Published var config: AppConfig {
        didSet {
            ConfigStore.shared.save(config)
            refreshAllStates()
            onWidgetConfigChanged?()
        }
    }

    @Published private(set) var runtimeStates: [UUID: RuleRuntimeState] = [:]
    @Published var bannerMessage: String?
    @Published var bannerIsError: Bool = false
    @Published var pendingForceQuit: ForceQuitRequest?
    @Published var installedApps: [InstalledApp] = []
    @Published var isScanningApps: Bool = false

    /// Tracked processes launched by ZoneShift (keyed by bundleIdentifier)
    private var managedProcesses: [String: ManagedProcessInfo] = [:]
    private var inFlightBundleIDs: Set<String> = []
    private var cooldownUntil: [String: Date] = [:]
    private var iconCache: [String: NSImage] = [:]
    nonisolated(unsafe) private var observers: [NSObjectProtocol] = []

    var onWidgetConfigChanged: (() -> Void)?

    init() {
        self.config = ConfigStore.shared.load()
        setupWorkspaceObservers()
        refreshAllStates()
        Task {
            await scanInstalledApps()
        }
    }

    deinit {
        for token in observers {
            NSWorkspace.shared.notificationCenter.removeObserver(token)
        }
    }

    // MARK: - App Discovery & Icons

    func scanInstalledApps() async {
        guard !isScanningApps else { return }
        isScanningApps = true
        let apps = await InstalledAppsScanner.scanAsync()
        self.installedApps = apps
        self.isScanningApps = false
    }

    func icon(forPath path: String) -> NSImage {
        if let cached = iconCache[path] {
            return cached
        }
        let img = NSWorkspace.shared.icon(forFile: path)
        img.size = NSSize(width: 64, height: 64)
        iconCache[path] = img
        return img
    }

    // MARK: - Rule CRUD

    func addRule(for app: InstalledApp, timeZoneID: String) {
        if let existingIndex = config.rules.firstIndex(where: { $0.bundleIdentifier == app.bundleIdentifier }) {
            config.rules[existingIndex].timeZoneIdentifier = timeZoneID
            config.rules[existingIndex].isEnabled = true
            config.rules[existingIndex].appPath = app.path
            showBanner("Updated \(app.name) to \(TimeZoneEntry.entry(for: timeZoneID).cityName).")
            return
        }

        let rule = AppRule(
            bundleIdentifier: app.bundleIdentifier,
            appName: app.name,
            appPath: app.path,
            timeZoneIdentifier: timeZoneID,
            isEnabled: true,
            autoWatch: true,
            launchMode: .workspace
        )
        config.rules.append(rule)
        showBanner("Added \(app.name) (\(TimeZoneEntry.entry(for: timeZoneID).cityName)). Click Launch or Relaunch to apply.")
    }

    func removeRule(_ rule: AppRule) {
        let wasShifted = isRunningWithShift(bundleID: rule.bundleIdentifier)
        config.rules.removeAll { $0.id == rule.id }
        runtimeStates.removeValue(forKey: rule.id)
        if wasShifted {
            showBanner("Removed \(rule.appName). If it is still open, relaunch it to return to Mac time.")
        }
    }

    func updateTimeZone(for ruleID: UUID, to tzID: String) {
        guard let idx = config.rules.firstIndex(where: { $0.id == ruleID }) else { return }
        config.rules[idx].timeZoneIdentifier = tzID
        config.rules[idx].isEnabled = true
    }

    func setEnabled(_ enabled: Bool, for ruleID: UUID) {
        guard let idx = config.rules.firstIndex(where: { $0.id == ruleID }) else { return }
        config.rules[idx].isEnabled = enabled
    }

    func setAutoWatch(_ enabled: Bool, for ruleID: UUID) {
        guard let idx = config.rules.firstIndex(where: { $0.id == ruleID }) else { return }
        config.rules[idx].autoWatch = enabled
    }

    func setLaunchMode(_ mode: LaunchMode, for ruleID: UUID) {
        guard let idx = config.rules.firstIndex(where: { $0.id == ruleID }) else { return }
        config.rules[idx].launchMode = mode
    }

    // MARK: - Launch / Relaunch / Restore

    func launchOrRelaunch(rule: AppRule, forceQuitIfStuck: Bool = false) async {
        guard FileManager.default.fileExists(atPath: rule.appPath) else {
            showBanner("App not found at \(rule.appPath)", isError: true)
            return
        }

        // Ensure rule is enabled when user explicitly launches it with TZ
        if let idx = config.rules.firstIndex(where: { $0.id == rule.id }), !config.rules[idx].isEnabled {
            config.rules[idx].isEnabled = true
        }

        let bundleID = rule.bundleIdentifier
        inFlightBundleIDs.insert(bundleID)
        cooldownUntil[bundleID] = Date().addingTimeInterval(10)
        runtimeStates[rule.id] = .transitioning("Relaunching...")

        defer {
            inFlightBundleIDs.remove(bundleID)
            cooldownUntil[bundleID] = Date().addingTimeInterval(8)
            refreshAllStates()
        }

        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        if !running.isEmpty {
            let terminated = await terminateApps(running, force: forceQuitIfStuck)
            if !terminated {
                pendingForceQuit = ForceQuitRequest(rule: rule, restoreSystemTime: false)
                showBanner("\(rule.appName) did not quit cleanly (maybe unsaved work).", isError: true)
                return
            }
            // Brief settle pause so LaunchServices clears old instance registration
            try? await Task.sleep(nanoseconds: 350_000_000)
        }

        do {
            let pid = try await spawnApp(rule: rule, timeZoneID: rule.timeZoneIdentifier)
            managedProcesses[bundleID] = ManagedProcessInfo(
                pid: pid,
                timeZoneID: rule.timeZoneIdentifier,
                launchedAt: Date()
            )
            showBanner("\(rule.appName) launched with \(TimeZoneEntry.entry(for: rule.timeZoneIdentifier).displayLabel).")
        } catch {
            showBanner("Failed to launch \(rule.appName): \(error.localizedDescription)", isError: true)
        }
    }

    /// Restores a single app back to the Mac's real system time and disables its override rule.
    func restoreToSystemTime(rule: AppRule, disableRule: Bool = true, forceQuitIfStuck: Bool = false) async {
        let bundleID = rule.bundleIdentifier
        if disableRule, let idx = config.rules.firstIndex(where: { $0.id == rule.id }) {
            config.rules[idx].isEnabled = false
        }

        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        guard !running.isEmpty else {
            managedProcesses.removeValue(forKey: bundleID)
            refreshAllStates()
            showBanner("\(rule.appName) reset to Mac system time.")
            return
        }

        inFlightBundleIDs.insert(bundleID)
        cooldownUntil[bundleID] = Date().addingTimeInterval(10)
        runtimeStates[rule.id] = .transitioning("Restoring Mac Time...")

        defer {
            inFlightBundleIDs.remove(bundleID)
            cooldownUntil[bundleID] = Date().addingTimeInterval(8)
            refreshAllStates()
        }

        let terminated = await terminateApps(running, force: forceQuitIfStuck)
        if !terminated {
            pendingForceQuit = ForceQuitRequest(rule: rule, restoreSystemTime: true)
            showBanner("\(rule.appName) did not quit cleanly while restoring Mac time.", isError: true)
            return
        }

        managedProcesses.removeValue(forKey: bundleID)
        try? await Task.sleep(nanoseconds: 350_000_000)

        do {
            _ = try await spawnApp(rule: rule, timeZoneID: nil)
            showBanner("\(rule.appName) restored to Mac system time.")
        } catch {
            showBanner("Closed \(rule.appName), but failed to reopen: \(error.localizedDescription)", isError: true)
        }
    }

    /// Pauses Auto-Watch & all overrides and relaunches any currently shifted apps back to Mac time (keeps saved rules).
    func pauseAndRestoreAllRunning() async {
        config.globalAutoWatch = false
        for idx in config.rules.indices {
            config.rules[idx].isEnabled = false
        }

        if config.calendarTimeZoneSupportToggledByApp {
            setCalendarTimeZoneSupport(enabled: false)
            config.calendarTimeZoneSupportToggledByApp = false
        }

        let shiftedRules = config.rules.filter { isRunningWithShift(bundleID: $0.bundleIdentifier) }
        var restoredCount = 0
        for rule in shiftedRules {
            await restoreToSystemTime(rule: rule, disableRule: true, forceQuitIfStuck: false)
            restoredCount += 1
        }

        managedProcesses.removeAll()
        refreshAllStates()

        if restoredCount > 0 {
            showBanner("Paused all overrides and restored \(restoredCount) running app(s) to Mac system time.")
        } else {
            showBanner("Paused all overrides and disabled Auto-Watch. All apps will use Mac system time.")
        }
    }

    /// Complete zero-out: restores all shifted running apps to Mac time, disables Auto-Watch, and clears every rule.
    func resetEverythingToFactory() async {
        await pauseAndRestoreAllRunning()
        config.rules.removeAll()
        runtimeStates.removeAll()
        showBanner("Reset complete: all rules cleared and apps restored to Mac system time.")
    }

    // MARK: - Spawning & Termination Helpers

    private func spawnApp(rule: AppRule, timeZoneID: String?) async throws -> pid_t {
        if let tz = timeZoneID, rule.launchMode == .directBinary {
            return try spawnDirectly(appURL: rule.appURL, timeZoneID: tz)
        }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        configuration.createsNewApplicationInstance = false
        if let tz = timeZoneID {
            configuration.environment = ["TZ": tz]
        } else {
            // Explicitly omit TZ so app inherits macOS system /etc/localtime
            configuration.environment = [:]
        }

        let app = try await NSWorkspace.shared.openApplication(at: rule.appURL, configuration: configuration)
        return app.processIdentifier
    }

    private func spawnDirectly(appURL: URL, timeZoneID: String) throws -> pid_t {
        guard let bundle = Bundle(url: appURL),
              let executableURL = bundle.executableURL else {
            throw NSError(
                domain: "ZoneShift",
                code: 101,
                userInfo: [NSLocalizedDescriptionKey: "Could not locate app executable inside \(appURL.lastPathComponent)."]
            )
        }

        let process = Process()
        process.executableURL = executableURL
        var env = ProcessInfo.processInfo.environment
        env["TZ"] = timeZoneID
        process.environment = env
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        return process.processIdentifier
    }

    private func terminateApps(_ apps: [NSRunningApplication], force: Bool) async -> Bool {
        for app in apps where !app.isTerminated {
            if force {
                app.forceTerminate()
            } else {
                app.terminate()
            }
        }

        let maxAttempts = force ? 25 : 50 // 2.5s or 5.0s at 100ms intervals
        for _ in 0..<maxAttempts {
            if apps.allSatisfy({ $0.isTerminated }) {
                return true
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        return apps.allSatisfy({ $0.isTerminated })
    }

    // MARK: - Auto-Watch & Workspace Observers

    private func setupWorkspaceObservers() {
        let nc = NSWorkspace.shared.notificationCenter

        let launchObserver = nc.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }
            let pid = app.processIdentifier
            let bundleID = app.bundleIdentifier
            Task { @MainActor [weak self] in
                self?.handleAppLaunched(pid: pid, bundleID: bundleID)
            }
        }

        let terminateObserver = nc.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }
            let pid = app.processIdentifier
            let bundleID = app.bundleIdentifier
            Task { @MainActor [weak self] in
                self?.handleAppTerminated(pid: pid, bundleID: bundleID)
            }
        }

        observers = [launchObserver, terminateObserver]
    }

    private func handleAppLaunched(pid: pid_t, bundleID: String?) {
        defer { refreshAllStates() }
        guard let bundleID else { return }

        // Ignore if this PID is already managed by us or launch is currently in flight / cooling down
        if let managed = managedProcesses[bundleID], managed.pid == pid {
            return
        }
        if inFlightBundleIDs.contains(bundleID) {
            return
        }
        if let until = cooldownUntil[bundleID], Date() < until {
            return
        }

        guard config.globalAutoWatch,
              let rule = config.rules.first(where: { $0.bundleIdentifier == bundleID && $0.isEnabled && $0.autoWatch }) else {
            return
        }

        // Auto-relaunch with the configured timezone!
        Task { @MainActor [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: 450_000_000)
            // Re-verify state after brief settle
            guard self.config.globalAutoWatch,
                  !self.inFlightBundleIDs.contains(bundleID),
                  self.managedProcesses[bundleID]?.pid != pid else {
                return
            }
            if let until = self.cooldownUntil[bundleID], Date() < until {
                return
            }
            await self.launchOrRelaunch(rule: rule, forceQuitIfStuck: false)
        }
    }

    private func handleAppTerminated(pid: pid_t, bundleID: String?) {
        if let bundleID, let managed = managedProcesses[bundleID], managed.pid == pid {
            managedProcesses.removeValue(forKey: bundleID)
        }
        refreshAllStates()
    }

    // MARK: - State Computation

    func refreshAllStates() {
        for rule in config.rules {
            if inFlightBundleIDs.contains(rule.bundleIdentifier) {
                continue
            }

            let running = NSRunningApplication.runningApplications(withBundleIdentifier: rule.bundleIdentifier)
                .filter { !$0.isTerminated }

            guard !running.isEmpty else {
                managedProcesses.removeValue(forKey: rule.bundleIdentifier)
                runtimeStates[rule.id] = .notRunning
                continue
            }

            if let managed = managedProcesses[rule.bundleIdentifier],
               running.contains(where: { $0.processIdentifier == managed.pid }) {
                if !rule.isEnabled {
                    runtimeStates[rule.id] = .needsRestore(activeTimeZoneID: managed.timeZoneID)
                } else if managed.timeZoneID != rule.timeZoneIdentifier {
                    runtimeStates[rule.id] = .needsRelaunch(
                        activeTimeZoneID: managed.timeZoneID,
                        targetTimeZoneID: rule.timeZoneIdentifier
                    )
                } else {
                    runtimeStates[rule.id] = .runningShifted(activeTimeZoneID: managed.timeZoneID)
                }
            } else {
                managedProcesses.removeValue(forKey: rule.bundleIdentifier)
                runtimeStates[rule.id] = .runningUnmanaged
            }
        }
    }

    func state(for rule: AppRule) -> RuleRuntimeState {
        runtimeStates[rule.id] ?? .notRunning
    }

    func isRunningWithShift(bundleID: String) -> Bool {
        guard let managed = managedProcesses[bundleID] else { return false }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        return running.contains(where: { !$0.isTerminated && $0.processIdentifier == managed.pid })
    }

    var activeShiftedCount: Int {
        config.rules.filter { state(for: $0).isShifted }.count
    }

    var hasAnyEnabledRule: Bool {
        config.rules.contains { $0.isEnabled }
    }

    // MARK: - Apple Calendar Built-in Helper

    func isCalendarTimeZoneSupportEnabled() -> Bool {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        task.arguments = ["read", "com.apple.iCal", "TimeZone support enabled"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let out = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return out == "1" || out?.lowercased() == "true"
        } catch {
            return false
        }
    }

    func setCalendarTimeZoneSupport(enabled: Bool) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        task.arguments = ["write", "com.apple.iCal", "TimeZone support enabled", "-bool", enabled ? "true" : "false"]
        try? task.run()
        task.waitUntilExit()
        if enabled {
            config.calendarTimeZoneSupportToggledByApp = true
            showBanner("Enabled Apple Calendar's built-in Time Zone Support.")
        } else {
            showBanner("Disabled Apple Calendar's built-in Time Zone Support.")
        }
    }

    // MARK: - Live Verification Self-Test

    func runTimeZoneSelfTest(targetTZ: String) async -> (systemOutput: String, shiftedOutput: String) {
        await Task.detached {
            func runDate(tz: String?) -> String {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/bin/date")
                p.arguments = ["+%Y-%m-%d %H:%M:%S %Z (%z)"]
                var env = ProcessInfo.processInfo.environment
                if let tz {
                    env["TZ"] = tz
                } else {
                    env.removeValue(forKey: "TZ")
                }
                p.environment = env
                let pipe = Pipe()
                p.standardOutput = pipe
                p.standardError = FileHandle.nullDevice
                try? p.run()
                p.waitUntilExit()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Error"
            }

            return (runDate(tz: nil), runDate(tz: targetTZ))
        }.value
    }

    // MARK: - Banner Feedback

    func showBanner(_ message: String, isError: Bool = false) {
        bannerMessage = message
        bannerIsError = isError
    }

    func dismissBanner() {
        bannerMessage = nil
        bannerIsError = false
    }
}
