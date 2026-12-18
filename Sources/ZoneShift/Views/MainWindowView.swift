import SwiftUI

struct MainWindowView: View {
    @ObservedObject var store: ZoneShiftStore

    @State private var searchText: String = ""
    @State private var showAppPicker: Bool = false
    @State private var showSettings: Bool = false
    @State private var showFactoryResetAlert: Bool = false

    private var filteredRules: [AppRule] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return store.config.rules }
        return store.config.rules.filter {
            $0.appName.lowercased().contains(q)
                || $0.timeZoneIdentifier.lowercased().contains(q)
                || TimeZoneEntry.entry(for: $0.timeZoneIdentifier).displayLabel.lowercased().contains(q)
        }
    }

    private var quickSuggestions: [(app: InstalledApp, defaultTZ: String, badge: String)] {
        let candidates: [(keywords: [String], tz: String, badge: String)] = [
            (["telegram"], "America/New_York", "US East"),
            (["whatsapp"], "Europe/Berlin", "Europe"),
            (["google chrome"], "Europe/Berlin", "Europe"),
            (["calendar"], "Asia/Dubai", "Dubai"),
            (["slack"], "America/Los_Angeles", "US West"),
            (["discord"], "Europe/London", "London")
        ]

        var found: [(InstalledApp, String, String)] = []
        let configured = Set(store.config.rules.map(\.bundleIdentifier))
        for item in candidates {
            if let match = store.installedApps.first(where: { app in
                !configured.contains(app.bundleIdentifier)
                    && item.keywords.contains(where: { app.name.lowercased().contains($0) })
            }) {
                found.append((match, item.tz, item.badge))
            }
        }
        return found
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { timeline in
            let now = timeline.date
            ZStack(alignment: .bottom) {
                AmbientGlassBackdrop(now: now)

                VStack(spacing: 16) {
                    heroSystemClockCard(now: now)
                        .padding(.horizontal, 22)
                        .padding(.top, 14)

                    if store.config.rules.isEmpty {
                        emptyStateView
                            .padding(.horizontal, 22)
                            .padding(.bottom, 22)
                    } else {
                        VStack(spacing: 12) {
                            if store.config.rules.count > 2 {
                                HStack(spacing: 8) {
                                    Image(systemName: "magnifyingglass")
                                        .foregroundStyle(.secondary)
                                    TextField("Filter apps or time zones...", text: $searchText)
                                        .textFieldStyle(.plain)
                                    if !searchText.isEmpty {
                                        Button { searchText = "" } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundStyle(.secondary)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .liquidGlassCapsule(interactive: false)
                                .padding(.horizontal, 22)
                            }

                            ScrollView {
                                LazyVStack(spacing: 12) {
                                    ForEach(filteredRules) { rule in
                                        RuleRowView(rule: rule, now: now, store: store)
                                            .transition(.asymmetric(
                                                insertion: .opacity.combined(with: .scale(scale: 0.97)),
                                                removal: .opacity
                                            ))
                                    }
                                }
                                .padding(.horizontal, 22)
                                .padding(.top, 2)
                                .padding(.bottom, store.bannerMessage == nil ? 24 : 74)
                            }
                        }
                    }
                }

                // Floating Liquid Glass notification pill
                if let banner = store.bannerMessage {
                    HStack(spacing: 10) {
                        Image(systemName: store.bannerIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .foregroundStyle(store.bannerIsError ? .orange : .green)
                        Text(banner)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(2)
                        Button {
                            withAnimation(.snappy) {
                                store.dismissBanner()
                            }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                                .padding(4)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .liquidGlassCapsule(
                        tint: store.bannerIsError ? Color.orange.opacity(0.18) : Color.green.opacity(0.14),
                        interactive: true
                    )
                    .shadow(color: .black.opacity(0.16), radius: 14, x: 0, y: 6)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 18)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy(duration: 0.28), value: store.bannerMessage)
            .animation(.snappy(duration: 0.28), value: store.config.rules.count)
        }
        .frame(minWidth: 820, minHeight: 540)
        .modifier(TransparentWindowToolbarModifier())
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Toggle(isOn: $store.config.globalAutoWatch) {
                    Label("Auto-Watch", systemImage: store.config.globalAutoWatch ? "eye.fill" : "eye")
                }
                .toggleStyle(.button)
                .tint(store.config.globalAutoWatch ? .indigo : nil)
                .help("Automatically relaunch configured apps with their assigned time zone whenever opened normally")

                Toggle(isOn: $store.config.showDesktopWidget) {
                    Label("Widget", systemImage: "macwindow.on.rectangle")
                }
                .toggleStyle(.button)
                .tint(store.config.showDesktopWidget ? .blue : nil)
                .help("Toggle the interactive Desktop Glass Widget")

                Menu {
                    Button {
                        Task { await store.pauseAndRestoreAllRunning() }
                    } label: {
                        Label("Pause All & Restore Running Apps", systemImage: "pause.circle")
                    }

                    Divider()

                    Button(role: .destructive) {
                        showFactoryResetAlert = true
                    } label: {
                        Label("Zero Out & Reset Everything...", systemImage: "arrow.counterclockwise.circle")
                    }
                } label: {
                    Label("Reset", systemImage: "arrow.counterclockwise")
                }
                .help("Pause overrides or zero out everything back to Mac system time")

                Button {
                    showSettings = true
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }

                Button {
                    showAppPicker = true
                } label: {
                    Label("Add App", systemImage: "plus")
                }
                .appleGlassButton(prominent: true)
            }
        }
        .sheet(isPresented: $showAppPicker) {
            AppPickerSheet(store: store)
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet(store: store)
        }
        .alert("Reset Everything to Zero?", isPresented: $showFactoryResetAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Zero Out & Restore", role: .destructive) {
                Task { await store.resetEverythingToFactory() }
            }
        } message: {
            Text("This disables Auto-Watch, relaunches any shifted apps back onto your Mac's real system time, and removes all saved app rules.")
        }
        .alert(item: $store.pendingForceQuit) { request in
            Alert(
                title: Text("\(request.rule.appName) Didn't Quit Automatically"),
                message: Text("It may have an open confirmation dialog or unsaved work. Save your work first, or choose Force Quit to relaunch immediately."),
                primaryButton: .destructive(Text("Force Quit & Relaunch")) {
                    Task {
                        if request.restoreSystemTime {
                            await store.restoreToSystemTime(rule: request.rule, disableRule: true, forceQuitIfStuck: true)
                        } else {
                            await store.launchOrRelaunch(rule: request.rule, forceQuitIfStuck: true)
                        }
                    }
                },
                secondaryButton: .cancel()
            )
        }
    }

    @ViewBuilder
    private func heroSystemClockCard(now: Date) -> some View {
        let sysTZ = TimeZone.autoupdatingCurrent.identifier
        let phase = DayPhase.forDate(now, in: sysTZ)

        HStack(spacing: 18) {
            AnalogClockDial(
                date: now,
                timeZoneID: sysTZ,
                size: 56,
                showSecondsHand: true
            )

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text("Mac System Clock")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))

                    Label("Untouched", systemImage: "checkmark.shield.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.green.opacity(0.16), in: Capsule())
                        .foregroundStyle(.green)
                }

                HStack(spacing: 6) {
                    Image(systemName: phase.symbolName)
                        .font(.caption)
                        .foregroundStyle(phase.accentColor)
                    Text(TimeZoneEntry.entry(for: sysTZ).displayLabel)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text(TimeZoneEntry.utcOffsetString(for: sysTZ, at: now))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text(TimeZoneEntry.formattedDate(for: sysTZ, at: now))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            AdaptiveGlassGroup(spacing: 8) {
                HStack(spacing: 14) {
                    VStack(alignment: .trailing, spacing: 3) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(store.activeShiftedCount > 0 ? Color.green : Color.secondary.opacity(0.4))
                                .frame(width: 7, height: 7)
                            Text("\(store.activeShiftedCount) Shifted")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(store.activeShiftedCount > 0 ? .primary : .secondary)
                        }
                        Text("\(store.config.rules.count) App\(store.config.rules.count == 1 ? "" : "s") Configured")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .liquidGlassCapsule(interactive: false)

                    Text(TimeZoneEntry.formattedTime(for: sysTZ, at: now, use24Hour: store.config.use24HourClock, includeSeconds: true))
                        .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.primary)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .liquidGlassCard(cornerRadius: 24, tint: phase.accentColor.opacity(0.06), interactive: false)
    }

    private var emptyStateView: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 10)

            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.blue.opacity(0.28), Color.cyan.opacity(0.22)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 82, height: 82)
                    .blur(radius: 12)

                Image(systemName: "clock.badge.checkmark")
                    .font(.system(size: 40, weight: .medium))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.blue, .cyan],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 74, height: 74)
                    .liquidGlassCard(cornerRadius: 22, interactive: false)
            }

            VStack(spacing: 8) {
                Text("Different Time Zones, Per App")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                Text("Keep Telegram on US time, Chrome or WhatsApp on Europe time, and Calendar on Dubai or Tehran time — while your Mac stays untouched.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }

            Button {
                showAppPicker = true
            } label: {
                Label("Add Your First App", systemImage: "plus")
                    .font(.headline)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
            }
            .appleGlassButton(prominent: true)
            .controlSize(.large)

            if !quickSuggestions.isEmpty {
                VStack(spacing: 10) {
                    Text("Quick Add from Your Mac")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    AdaptiveGlassGroup(spacing: 8) {
                        HStack(spacing: 10) {
                            ForEach(quickSuggestions.prefix(4), id: \.app.id) { item in
                                Button {
                                    withAnimation(.snappy) {
                                        store.addRule(for: item.app, timeZoneID: item.defaultTZ)
                                    }
                                } label: {
                                    HStack(spacing: 7) {
                                        Image(nsImage: store.icon(forPath: item.app.path))
                                            .resizable()
                                            .frame(width: 20, height: 20)
                                        Text(item.app.name)
                                            .font(.caption.weight(.semibold))
                                        Text(item.badge)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .liquidGlassCapsule(interactive: true)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.top, 4)
            }

            Spacer(minLength: 10)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .liquidGlassCard(cornerRadius: 26, interactive: false)
    }
}
