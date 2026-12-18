import SwiftUI

struct RuleRowView: View {
    let rule: AppRule
    let now: Date
    @ObservedObject var store: ZoneShiftStore

    @State private var showTimeZonePicker = false
    @State private var isHovered = false

    private var runtimeState: RuleRuntimeState {
        store.state(for: rule)
    }

    private var effectiveTimeZoneID: String {
        rule.isEnabled ? rule.timeZoneIdentifier : TimeZone.autoupdatingCurrent.identifier
    }

    private var statusColor: Color {
        switch runtimeState {
        case .notRunning:
            return .secondary
        case .runningUnmanaged:
            return .blue
        case .runningShifted:
            return .green
        case .needsRelaunch, .needsRestore:
            return .orange
        case .transitioning:
            return .purple
        }
    }

    private var cardTint: Color? {
        switch runtimeState {
        case .runningShifted:
            return Color.green.opacity(0.08)
        case .needsRelaunch, .needsRestore:
            return Color.orange.opacity(0.10)
        default:
            return isHovered ? Color.accentColor.opacity(0.05) : nil
        }
    }

    var body: some View {
        let phase = DayPhase.forDate(now, in: effectiveTimeZoneID)

        HStack(spacing: 16) {
            // App icon with subtle glass pedestal & status dot
            ZStack(alignment: .bottomTrailing) {
                Image(nsImage: store.icon(forPath: rule.appPath))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 48, height: 48)
                    .shadow(color: .black.opacity(0.16), radius: 5, x: 0, y: 2)
                    .opacity(rule.isEnabled ? 1.0 : 0.48)

                Circle()
                    .fill(statusColor)
                    .frame(width: 12, height: 12)
                    .overlay(Circle().stroke(.white.opacity(0.85), lineWidth: 2))
                    .shadow(color: statusColor.opacity(0.5), radius: 3)
                    .offset(x: 2, y: 2)
            }

            // App info & timezone glass pill
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(rule.appName)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(rule.isEnabled ? .primary : .secondary)

                    Text(runtimeState.label)
                        .font(.system(size: 11, weight: .medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(statusColor.opacity(0.16), in: Capsule())
                        .foregroundStyle(statusColor)

                    if rule.isEnabled && rule.autoWatch && store.config.globalAutoWatch {
                        Label("Auto", systemImage: "eye.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(.indigo.opacity(0.16), in: Capsule())
                            .foregroundStyle(.indigo)
                    }
                }

                HStack(spacing: 8) {
                    Button {
                        showTimeZonePicker = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: phase.symbolName)
                                .font(.caption)
                                .foregroundStyle(phase.accentColor)
                            Text(TimeZoneEntry.entry(for: rule.timeZoneIdentifier).displayLabel)
                                .font(.subheadline.weight(.medium))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                            Text(TimeZoneEntry.utcOffsetString(for: rule.timeZoneIdentifier, at: now))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: true, vertical: false)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .liquidGlassCapsule(interactive: true)
                    }
                    .buttonStyle(.plain)
                    .layoutPriority(1)

                    Text(TimeZoneEntry.relativeOffsetToSystem(for: rule.timeZoneIdentifier, at: now))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                if rule.isAppleCalendar {
                    HStack(spacing: 5) {
                        Image(systemName: "calendar.badge.clock")
                            .font(.caption2)
                        Text("Tip: Enable Calendar Time Zone Support in ••• menu for full in-app zone control.")
                            .font(.caption2)
                    }
                    .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 10)

            // Apple World Clock–inspired analog + digital live clock
            HStack(spacing: 12) {
                AnalogClockDial(
                    date: now,
                    timeZoneID: effectiveTimeZoneID,
                    size: 40,
                    showSecondsHand: true
                )
                .opacity(rule.isEnabled ? 1.0 : 0.45)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(TimeZoneEntry.formattedTime(
                        for: effectiveTimeZoneID,
                        at: now,
                        use24Hour: store.config.use24HourClock,
                        includeSeconds: true
                    ))
                    .font(.system(size: 19, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(rule.isEnabled ? .primary : .secondary)

                    HStack(spacing: 4) {
                        Text(TimeZoneEntry.formattedDate(for: effectiveTimeZoneID, at: now))
                        Text("·")
                        Text(TimeZoneEntry.abbreviation(for: effectiveTimeZoneID, at: now))
                    }
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                }
                .frame(minWidth: 112, alignment: .trailing)
            }

            // Right control cluster
            HStack(spacing: 10) {
                Toggle("", isOn: Binding(
                    get: { rule.isEnabled },
                    set: { newVal in
                        withAnimation(.snappy) {
                            store.setEnabled(newVal, for: rule.id)
                        }
                    }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .help(rule.isEnabled ? "Pause time zone override for \(rule.appName)" : "Enable time zone override for \(rule.appName)")

                primaryActionButton

                Menu {
                    Button {
                        Task { await store.launchOrRelaunch(rule: rule) }
                    } label: {
                        Label(runtimeState.isRunning ? "Relaunch with Assigned TZ" : "Launch with Assigned TZ", systemImage: "arrow.clockwise")
                    }

                    Button {
                        Task { await store.restoreToSystemTime(rule: rule, disableRule: true) }
                    } label: {
                        Label("Reset to Mac System Time", systemImage: "arrow.counterclockwise")
                    }

                    Divider()

                    Toggle("Auto-Watch This App", isOn: Binding(
                        get: { rule.autoWatch },
                        set: { store.setAutoWatch($0, for: rule.id) }
                    ))

                    Menu("Launch Method") {
                        ForEach(LaunchMode.allCases) { mode in
                            Button {
                                store.setLaunchMode(mode, for: rule.id)
                            } label: {
                                if rule.launchMode == mode {
                                    Label(mode.displayName, systemImage: "checkmark")
                                } else {
                                    Text(mode.displayName)
                                }
                            }
                        }
                    }

                    if rule.isAppleCalendar {
                        Divider()
                        let calEnabled = store.isCalendarTimeZoneSupportEnabled()
                        Button {
                            store.setCalendarTimeZoneSupport(enabled: !calEnabled)
                        } label: {
                            Label(
                                calEnabled ? "Disable Calendar Time Zone Support" : "Enable Calendar Time Zone Support",
                                systemImage: "calendar.badge.clock"
                            )
                        }
                    }

                    Divider()

                    Button(role: .destructive) {
                        withAnimation(.snappy) {
                            store.removeRule(rule)
                        }
                    } label: {
                        Label("Remove Rule", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 28, height: 28)
                        .liquidGlassCapsule(interactive: true)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .liquidGlassCard(cornerRadius: 22, tint: cardTint, interactive: true)
        .scaleEffect(isHovered ? 1.005 : 1.0)
        .animation(.snappy(duration: 0.2), value: isHovered)
        .onHover { hovering in
            isHovered = hovering
        }
        .sheet(isPresented: $showTimeZonePicker) {
            TimeZonePickerSheet(
                title: "Time Zone for \(rule.appName)",
                currentTimeZoneID: rule.timeZoneIdentifier,
                use24Hour: store.config.use24HourClock
            ) { newTZ in
                withAnimation(.snappy) {
                    store.updateTimeZone(for: rule.id, to: newTZ)
                }
            }
        }
    }

    @ViewBuilder
    private var primaryActionButton: some View {
        switch runtimeState {
        case .transitioning:
            ProgressView()
                .controlSize(.small)
                .frame(width: 94)
        case .needsRestore:
            Button {
                Task { await store.restoreToSystemTime(rule: rule, disableRule: true) }
            } label: {
                Label("Restore", systemImage: "arrow.counterclockwise")
                    .font(.subheadline.weight(.medium))
                    .frame(minWidth: 82)
            }
            .appleGlassButton(prominent: true)
            .tint(.orange)
            .help("Relaunch \(rule.appName) back on Mac system time")
        case .notRunning:
            Button {
                Task { await store.launchOrRelaunch(rule: rule) }
            } label: {
                Label("Launch", systemImage: "play.fill")
                    .font(.subheadline.weight(.medium))
                    .frame(minWidth: 82)
            }
            .appleGlassButton(prominent: true)
            .disabled(!rule.isEnabled)
        case .runningUnmanaged, .needsRelaunch:
            Button {
                Task { await store.launchOrRelaunch(rule: rule) }
            } label: {
                Label("Relaunch", systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.medium))
                    .frame(minWidth: 82)
            }
            .appleGlassButton(prominent: true)
            .tint(runtimeState == .runningUnmanaged ? .accentColor : .orange)
            .disabled(!rule.isEnabled)
        case .runningShifted:
            Button {
                Task { await store.restoreToSystemTime(rule: rule, disableRule: true) }
            } label: {
                Label("Reset", systemImage: "arrow.counterclockwise")
                    .font(.subheadline.weight(.medium))
                    .frame(minWidth: 82)
            }
            .appleGlassButton(prominent: false)
            .help("Disable override and relaunch \(rule.appName) with Mac system time")
        }
    }
}
