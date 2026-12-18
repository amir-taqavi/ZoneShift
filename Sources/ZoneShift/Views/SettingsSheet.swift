import AppKit
import SwiftUI

struct SettingsSheet: View {
    @ObservedObject var store: ZoneShiftStore
    @StateObject private var loginItem = LoginItemService()
    @Environment(\.dismiss) private var dismiss

    @State private var testTargetTZ: String = "America/New_York"
    @State private var testResult: (system: String, shifted: String)?
    @State private var isTesting: Bool = false
    @State private var showFactoryResetAlert: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Settings & Diagnostics")
                    .font(.headline)
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)

            Divider()

            Form {
                Section("General") {
                    Toggle("Auto-Watch Mode (relaunch configured apps when opened normally)", isOn: $store.config.globalAutoWatch)
                    Toggle("Use 24-Hour Clock Display", isOn: $store.config.use24HourClock)
                    Toggle("Launch ZoneShift at Login", isOn: Binding(
                        get: { loginItem.isEnabled },
                        set: { loginItem.setEnabled($0) }
                    ))
                    if let msg = loginItem.statusMessage {
                        Text(msg)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }

                Section("Desktop Widget") {
                    Toggle("Show Desktop Widget", isOn: $store.config.showDesktopWidget)

                    Picker("Widget Layer", selection: $store.config.widgetPinMode) {
                        ForEach(WidgetPinMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    Picker("Widget Size", selection: $store.config.widgetSizeMode) {
                        Text("Compact").tag(WidgetSizeMode.compact)
                        Text("Expanded").tag(WidgetSizeMode.expanded)
                    }
                    .pickerStyle(.segmented)
                }

                Section("Live Time Zone Injection Verification") {
                    HStack {
                        Picker("Test Zone", selection: $testTargetTZ) {
                            ForEach(TimeZoneEntry.presets) { preset in
                                Text(preset.displayLabel).tag(preset.identifier)
                            }
                        }

                        Button {
                            runSelfTest()
                        } label: {
                            if isTesting {
                                ProgressView().controlSize(.small)
                            } else {
                                Text("Run Test")
                            }
                        }
                        .disabled(isTesting)
                    }

                    if let testResult {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Mac System Process:")
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(testResult.system)
                                    .font(.system(.caption, design: .monospaced))
                            }
                            HStack {
                                Text("Shifted Process (TZ):")
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(testResult.shifted)
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(.green)
                            }
                        }
                        .padding(8)
                        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
                    }
                }

                Section("Reset & Restore") {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Pause & Restore All Running Apps")
                                .font(.body.weight(.medium))
                            Text("Disables Auto-Watch and overrides, relaunches shifted apps on Mac time, and keeps your saved list.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Pause & Restore") {
                            Task { await store.pauseAndRestoreAllRunning() }
                        }
                    }

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Zero Out Everything")
                                .font(.body.weight(.medium))
                            Text("Restores all shifted apps to Mac time, disables Auto-Watch, and deletes all saved rules.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Reset All", role: .destructive) {
                            showFactoryResetAlert = true
                        }
                    }

                    HStack {
                        Text("Configuration File")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Reveal in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([ConfigStore.shared.configURL])
                        }
                    }
                }

                Section("macOS Notes") {
                    Text("• Your Mac's real system clock is never modified.\n• Apps read their TZ variable at startup, so already-open apps must be relaunched.\n• If an app ignores Standard Launch, switch its Launch Method to 'Direct Executable Launch' in its ••• menu.\n• Some strictly sandboxed Mac App Store apps or system daemons (like CalendarAgent alerts) may still follow the Mac's system time zone.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 540, height: 590)
        .alert("Reset Everything to Zero?", isPresented: $showFactoryResetAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Zero Out & Restore", role: .destructive) {
                Task { await store.resetEverythingToFactory() }
            }
        } message: {
            Text("This will disable Auto-Watch, relaunch any shifted apps back to your Mac's system time, and delete all configured app rules.")
        }
    }

    private func runSelfTest() {
        isTesting = true
        Task {
            let result = await store.runTimeZoneSelfTest(targetTZ: testTargetTZ)
            testResult = (result.systemOutput, result.shiftedOutput)
            isTesting = false
        }
    }
}
