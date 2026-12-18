import AppKit
import SwiftUI

struct MenuBarPopoverView: View {
    @ObservedObject var store: ZoneShiftStore
    let openMainWindow: () -> Void

    @State private var confirmFactoryReset = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { timeline in
            let now = timeline.date
            let sysTZ = TimeZone.autoupdatingCurrent.identifier

            VStack(spacing: 12) {
                // Header: Live Mac Clock
                HStack(spacing: 12) {
                    AnalogClockDial(date: now, timeZoneID: sysTZ, size: 36, showSecondsHand: true)

                    VStack(alignment: .leading, spacing: 1) {
                        Text("ZoneShift")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                        Text("Mac · \(TimeZoneEntry.entry(for: sysTZ).cityName)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Text(TimeZoneEntry.formattedTime(for: sysTZ, at: now, use24Hour: store.config.use24HourClock, includeSeconds: true))
                        .font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit())
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .liquidGlassCard(cornerRadius: 16, interactive: false)

                // Control Center–style Glass Tile Toggles
                HStack(spacing: 10) {
                    controlTile(
                        title: "Auto-Watch",
                        subtitle: store.config.globalAutoWatch ? "Active" : "Off",
                        symbol: store.config.globalAutoWatch ? "eye.fill" : "eye",
                        tint: .indigo,
                        isOn: store.config.globalAutoWatch
                    ) {
                        withAnimation(.snappy) {
                            store.config.globalAutoWatch.toggle()
                        }
                    }

                    controlTile(
                        title: "Widget",
                        subtitle: store.config.showDesktopWidget ? "Visible" : "Hidden",
                        symbol: "macwindow.on.rectangle",
                        tint: .blue,
                        isOn: store.config.showDesktopWidget
                    ) {
                        withAnimation(.snappy) {
                            store.config.showDesktopWidget.toggle()
                        }
                    }
                }

                // Configured Apps List
                if store.config.rules.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "globe")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                        Text("No Apps Configured")
                            .font(.subheadline.weight(.semibold))
                        Text("Open ZoneShift to add Telegram, Chrome, WhatsApp, Calendar, or any Mac app.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity)
                    .liquidGlassCard(cornerRadius: 16, interactive: false)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 7) {
                            ForEach(store.config.rules) { rule in
                                menuBarRuleRow(rule: rule, now: now)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .frame(maxHeight: 270)
                }

                // Quick Reset Strip (if any active/enabled)
                if store.activeShiftedCount > 0 || store.hasAnyEnabledRule {
                    Button {
                        Task { await store.pauseAndRestoreAllRunning() }
                    } label: {
                        HStack {
                            Image(systemName: "arrow.counterclockwise")
                            Text("Pause All & Restore Mac Time")
                                .font(.caption.weight(.semibold))
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .liquidGlassCard(cornerRadius: 12, tint: Color.orange.opacity(0.14), interactive: true)
                    }
                    .buttonStyle(.plain)
                }

                // Footer controls
                HStack(spacing: 8) {
                    Button {
                        openMainWindow()
                    } label: {
                        Label("Open App", systemImage: "macwindow")
                            .font(.caption.weight(.semibold))
                    }
                    .appleGlassButton(prominent: true)
                    .controlSize(.small)

                    Spacer()

                    if !store.config.rules.isEmpty {
                        Button(role: .destructive) {
                            confirmFactoryReset = true
                        } label: {
                            Text("Zero Out")
                                .font(.caption.weight(.medium))
                        }
                        .appleGlassButton(prominent: false)
                        .controlSize(.small)
                        .foregroundStyle(.red)
                    }

                    Button("Quit") {
                        NSApplication.shared.terminate(nil)
                    }
                    .appleGlassButton(prominent: false)
                    .controlSize(.small)
                }
            }
            .padding(14)
        }
        .frame(width: 356)
        .confirmationDialog(
            "Zero Out & Reset Everything?",
            isPresented: $confirmFactoryReset
        ) {
            Button("Zero Out & Restore Mac Time", role: .destructive) {
                Task { await store.resetEverythingToFactory() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("All shifted apps will be restored to Mac system time and all saved rules will be removed.")
        }
    }

    @ViewBuilder
    private func controlTile(
        title: String,
        subtitle: String,
        symbol: String,
        tint: Color,
        isOn: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(isOn ? tint : Color.primary.opacity(0.12))
                        .frame(width: 30, height: 30)
                    Image(systemName: symbol)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isOn ? .white : .primary)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.caption.weight(.semibold))
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(isOn ? tint : .secondary)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .liquidGlassCard(cornerRadius: 15, tint: isOn ? tint.opacity(0.14) : nil, interactive: true)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func menuBarRuleRow(rule: AppRule, now: Date) -> some View {
        let state = store.state(for: rule)
        let effectiveTZ = rule.isEnabled ? rule.timeZoneIdentifier : TimeZone.autoupdatingCurrent.identifier
        let phase = DayPhase.forDate(now, in: effectiveTZ)
        let dotColor: Color = {
            switch state {
            case .runningShifted: return .green
            case .needsRelaunch, .needsRestore: return .orange
            case .runningUnmanaged: return .blue
            case .transitioning: return .purple
            case .notRunning: return .secondary
            }
        }()

        HStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                Image(nsImage: store.icon(forPath: rule.appPath))
                    .resizable()
                    .frame(width: 28, height: 28)
                    .opacity(rule.isEnabled ? 1 : 0.45)
                Circle()
                    .fill(dotColor)
                    .frame(width: 9, height: 9)
                    .overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 1.5))
                    .offset(x: 2, y: 2)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(rule.appName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Image(systemName: phase.symbolName)
                        .font(.system(size: 9))
                        .foregroundStyle(phase.accentColor)
                    Text("\(TimeZoneEntry.entry(for: rule.timeZoneIdentifier).cityName) · \(TimeZoneEntry.abbreviation(for: rule.timeZoneIdentifier, at: now))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            Text(TimeZoneEntry.formattedTime(
                for: effectiveTZ,
                at: now,
                use24Hour: store.config.use24HourClock,
                includeSeconds: false
            ))
            .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
            .foregroundStyle(rule.isEnabled ? .primary : .secondary)

            if case .runningShifted = state {
                Button {
                    Task { await store.restoreToSystemTime(rule: rule, disableRule: true) }
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.caption.weight(.semibold))
                }
                .appleGlassButton(prominent: false)
                .controlSize(.small)
                .help("Reset \(rule.appName) to Mac time")
            } else if case .needsRestore = state {
                Button {
                    Task { await store.restoreToSystemTime(rule: rule, disableRule: true) }
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.caption.weight(.semibold))
                }
                .appleGlassButton(prominent: true)
                .tint(.orange)
                .controlSize(.small)
                .help("Restore \(rule.appName) to Mac time")
            } else {
                Button {
                    Task { await store.launchOrRelaunch(rule: rule) }
                } label: {
                    Image(systemName: state.isRunning ? "arrow.clockwise" : "play.fill")
                        .font(.caption.weight(.semibold))
                }
                .appleGlassButton(prominent: true)
                .controlSize(.small)
                .disabled(!rule.isEnabled)
                .help(state.isRunning ? "Relaunch \(rule.appName) with assigned TZ" : "Launch \(rule.appName) with assigned TZ")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .liquidGlassCard(cornerRadius: 14, interactive: true)
    }
}
