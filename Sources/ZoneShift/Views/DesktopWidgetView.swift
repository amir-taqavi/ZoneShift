import SwiftUI

struct DesktopWidgetView: View {
    @ObservedObject var store: ZoneShiftStore
    let openMainWindow: () -> Void
    let closeWidget: () -> Void

    @State private var isHovered = false

    private var isCompact: Bool {
        store.config.widgetSizeMode == .compact
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { timeline in
            let now = timeline.date
            let sysTZ = TimeZone.autoupdatingCurrent.identifier

            VStack(spacing: 0) {
                // Concentric Apple-style Widget Header
                HStack(spacing: 9) {
                    AnalogClockDial(
                        date: now,
                        timeZoneID: sysTZ,
                        size: isCompact ? 26 : 32,
                        showSecondsHand: !isCompact
                    )

                    VStack(alignment: .leading, spacing: 0) {
                        Text("ZoneShift")
                            .font(.system(size: isCompact ? 12 : 13, weight: .bold, design: .rounded))
                        Text("Mac · \(TimeZoneEntry.formattedTime(for: sysTZ, at: now, use24Hour: store.config.use24HourClock, includeSeconds: !isCompact))")
                            .font(.system(size: 10, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    HStack(spacing: 5) {
                        Button {
                            withAnimation(.snappy) {
                                store.config.widgetPinMode = (store.config.widgetPinMode == .desktop) ? .floating : .desktop
                            }
                        } label: {
                            Image(systemName: store.config.widgetPinMode == .floating ? "pin.fill" : "pin")
                                .font(.system(size: 10, weight: .semibold))
                                .frame(width: 22, height: 22)
                                .foregroundStyle(store.config.widgetPinMode == .floating ? .blue : .secondary)
                                .liquidGlassCapsule(
                                    tint: store.config.widgetPinMode == .floating ? Color.blue.opacity(0.18) : nil,
                                    interactive: true
                                )
                        }
                        .buttonStyle(.plain)
                        .help(store.config.widgetPinMode == .floating ? "Floating on top (click to pin to Desktop)" : "Pinned to Desktop (click to float on top)")

                        Button {
                            withAnimation(.snappy) {
                                store.config.widgetSizeMode = isCompact ? .expanded : .compact
                            }
                        } label: {
                            Image(systemName: isCompact ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left")
                                .font(.system(size: 10, weight: .semibold))
                                .frame(width: 22, height: 22)
                                .foregroundStyle(.secondary)
                                .liquidGlassCapsule(interactive: true)
                        }
                        .buttonStyle(.plain)
                        .help(isCompact ? "Expand widget" : "Compact widget")

                        Button {
                            closeWidget()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .frame(width: 22, height: 22)
                                .foregroundStyle(.secondary)
                                .liquidGlassCapsule(interactive: true)
                        }
                        .buttonStyle(.plain)
                        .help("Hide Desktop Widget")
                    }
                    .opacity(isHovered ? 1.0 : 0.72)
                }
                .padding(.horizontal, 14)
                .padding(.top, 13)
                .padding(.bottom, 10)

                if store.config.rules.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "globe")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                        Text("No App Time Zones")
                            .font(.caption.weight(.semibold))
                        Text("Add apps in ZoneShift to track their live clocks right on your desktop.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button("Open ZoneShift") {
                            openMainWindow()
                        }
                        .appleGlassButton(prominent: true)
                        .controlSize(.small)
                        .padding(.top, 2)
                    }
                    .padding(16)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 7) {
                            ForEach(store.config.rules) { rule in
                                widgetRuleRow(rule: rule, now: now)
                            }
                        }
                        .padding(.horizontal, 11)
                        .padding(.bottom, isCompact ? 11 : 8)
                    }
                    .frame(maxHeight: isCompact ? 190 : 290)
                }

                if !isCompact {
                    HStack(spacing: 8) {
                        Button {
                            withAnimation(.snappy) {
                                store.config.globalAutoWatch.toggle()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: store.config.globalAutoWatch ? "eye.fill" : "eye")
                                Text("Auto")
                            }
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .liquidGlassCapsule(
                                tint: store.config.globalAutoWatch ? Color.indigo.opacity(0.24) : nil,
                                interactive: true
                            )
                            .foregroundStyle(store.config.globalAutoWatch ? .indigo : .secondary)
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        if store.activeShiftedCount > 0 || store.hasAnyEnabledRule {
                            Button {
                                Task { await store.pauseAndRestoreAllRunning() }
                            } label: {
                                Label("Reset All", systemImage: "arrow.counterclockwise")
                                    .font(.caption2.weight(.semibold))
                            }
                            .appleGlassButton(prominent: false)
                            .controlSize(.small)
                        }

                        Button {
                            openMainWindow()
                        } label: {
                            Image(systemName: "macwindow")
                                .font(.caption2.weight(.semibold))
                        }
                        .appleGlassButton(prominent: false)
                        .controlSize(.small)
                        .help("Open ZoneShift Main Window")
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                }
            }
            .frame(width: isCompact ? 260 : 320)
            .liquidGlassCard(cornerRadius: 26, interactive: false)
            .shadow(color: .black.opacity(0.22), radius: 22, x: 0, y: 10)
        }
        .padding(12)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.16)) {
                isHovered = hovering
            }
        }
    }

    @ViewBuilder
    private func widgetRuleRow(rule: AppRule, now: Date) -> some View {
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

        HStack(spacing: 9) {
            ZStack(alignment: .bottomTrailing) {
                Image(nsImage: store.icon(forPath: rule.appPath))
                    .resizable()
                    .frame(width: isCompact ? 24 : 28, height: isCompact ? 24 : 28)
                    .opacity(rule.isEnabled ? 1 : 0.45)

                Circle()
                    .fill(dotColor)
                    .frame(width: 8, height: 8)
                    .overlay(Circle().stroke(.white.opacity(0.85), lineWidth: 1.5))
                    .offset(x: 2, y: 2)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(rule.appName)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                if !isCompact {
                    HStack(spacing: 4) {
                        Image(systemName: phase.symbolName)
                            .font(.system(size: 9))
                            .foregroundStyle(phase.accentColor)
                        Text("\(TimeZoneEntry.entry(for: rule.timeZoneIdentifier).cityName) · \(TimeZoneEntry.utcOffsetString(for: rule.timeZoneIdentifier, at: now))")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 0) {
                Text(TimeZoneEntry.formattedTime(
                    for: effectiveTZ,
                    at: now,
                    use24Hour: store.config.use24HourClock,
                    includeSeconds: !isCompact
                ))
                .font(.system(size: isCompact ? 13 : 14, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(rule.isEnabled ? .primary : .secondary)

                if !isCompact {
                    Text(TimeZoneEntry.abbreviation(for: effectiveTZ, at: now))
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }

            if case .runningShifted = state {
                Button {
                    Task { await store.restoreToSystemTime(rule: rule, disableRule: true) }
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 24, height: 24)
                        .liquidGlassCapsule(interactive: true)
                }
                .buttonStyle(.plain)
                .help("Reset \(rule.appName) to Mac time")
            } else {
                Button {
                    Task { await store.launchOrRelaunch(rule: rule) }
                } label: {
                    Image(systemName: state.isRunning ? "arrow.clockwise" : "play.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(rule.isEnabled ? Color.accentColor : Color.secondary.opacity(0.35)))
                }
                .buttonStyle(.plain)
                .disabled(!rule.isEnabled)
                .help(state.isRunning ? "Relaunch \(rule.appName)" : "Launch \(rule.appName)")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.7)
        )
    }
}
