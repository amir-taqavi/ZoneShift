import AppKit
import SwiftUI

struct AppPickerSheet: View {
    @ObservedObject var store: ZoneShiftStore
    @Environment(\.dismiss) private var dismiss

    @State private var searchText: String = ""
    @State private var selectedApp: InstalledApp?
    @State private var selectedTimeZoneID: String = "America/New_York"
    @State private var showTimeZonePicker: Bool = false

    private var filteredApps: [InstalledApp] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return store.installedApps }
        return store.installedApps.filter {
            $0.name.lowercased().contains(q) || $0.bundleIdentifier.lowercased().contains(q)
        }
    }

    private var configuredBundleIDs: Set<String> {
        Set(store.config.rules.map(\.bundleIdentifier))
    }

    var body: some View {
        ZStack {
            AmbientGlassBackdrop(now: Date())

            VStack(spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Add Application")
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                        Text("Choose any installed Mac app and assign its dedicated time zone.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Browse .app...") {
                        browseForApp()
                    }
                    .appleGlassButton(prominent: false)

                    Button("Cancel") { dismiss() }
                        .appleGlassButton(prominent: false)
                        .keyboardShortcut(.cancelAction)
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search Telegram, Chrome, WhatsApp, Calendar...", text: $searchText)
                        .textFieldStyle(.plain)
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .liquidGlassCapsule(interactive: false)
                .padding(.horizontal, 18)

                if store.isScanningApps && store.installedApps.isEmpty {
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("Scanning Applications...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 7) {
                            ForEach(filteredApps) { app in
                                let isSelected = selectedApp?.id == app.id
                                let alreadyAdded = configuredBundleIDs.contains(app.bundleIdentifier)
                                Button {
                                    withAnimation(.snappy(duration: 0.16)) {
                                        selectedApp = app
                                    }
                                } label: {
                                    HStack(spacing: 11) {
                                        Image(nsImage: store.icon(forPath: app.path))
                                            .resizable()
                                            .aspectRatio(contentMode: .fit)
                                            .frame(width: 30, height: 30)

                                        VStack(alignment: .leading, spacing: 1) {
                                            HStack(spacing: 6) {
                                                Text(app.name)
                                                    .font(.subheadline.weight(isSelected ? .bold : .medium))
                                                if alreadyAdded {
                                                    Text("Configured")
                                                        .font(.caption2.weight(.semibold))
                                                        .padding(.horizontal, 7)
                                                        .padding(.vertical, 1)
                                                        .background(.blue.opacity(0.16), in: Capsule())
                                                        .foregroundStyle(.blue)
                                                }
                                            }
                                            Text(app.bundleIdentifier)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }

                                        Spacer()

                                        if isSelected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.title3)
                                                .foregroundStyle(.blue)
                                        }
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .liquidGlassCard(
                                        cornerRadius: 14,
                                        tint: isSelected ? Color.accentColor.opacity(0.16) : nil,
                                        interactive: true
                                    )
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 2)
                    }
                }

                // Bottom Liquid Glass Dock Bar
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Button {
                            showTimeZonePicker = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "globe")
                                    .foregroundStyle(.tint)
                                Text(TimeZoneEntry.entry(for: selectedTimeZoneID).displayLabel)
                                    .font(.subheadline.weight(.medium))
                                    .lineLimit(1)
                                Text(TimeZoneEntry.utcOffsetString(for: selectedTimeZoneID))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .liquidGlassCapsule(interactive: true)
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        Button("Add App") {
                            if let app = selectedApp {
                                store.addRule(for: app, timeZoneID: selectedTimeZoneID)
                                dismiss()
                            }
                        }
                        .appleGlassButton(prominent: true)
                        .disabled(selectedApp == nil)
                        .keyboardShortcut(.defaultAction)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(quickChips, id: \.id) { chip in
                                let active = selectedTimeZoneID == chip.id
                                Button(chip.label) {
                                    withAnimation(.snappy(duration: 0.16)) {
                                        selectedTimeZoneID = chip.id
                                    }
                                }
                                .buttonStyle(.plain)
                                .font(.caption.weight(active ? .semibold : .medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .liquidGlassCapsule(
                                    tint: active ? Color.accentColor.opacity(0.24) : nil,
                                    interactive: true
                                )
                                .foregroundStyle(active ? Color.accentColor : Color.primary)
                            }
                        }
                    }
                }
                .padding(14)
                .liquidGlassCard(cornerRadius: 20, interactive: false)
                .padding(.horizontal, 18)
                .padding(.bottom, 16)
            }
        }
        .frame(width: 560, height: 580)
        .sheet(isPresented: $showTimeZonePicker) {
            TimeZonePickerSheet(
                title: "Select Time Zone",
                currentTimeZoneID: selectedTimeZoneID,
                use24Hour: store.config.use24HourClock
            ) { newTZ in
                selectedTimeZoneID = newTZ
            }
        }
    }

    private var quickChips: [(id: String, label: String)] {
        [
            ("America/New_York", "US East"),
            ("America/Los_Angeles", "US West"),
            ("Europe/London", "London"),
            ("Europe/Berlin", "Europe"),
            ("Asia/Dubai", "Dubai"),
            ("Asia/Tehran", "Tehran"),
            ("Asia/Tokyo", "Tokyo"),
            ("UTC", "UTC")
        ]
    }

    private func browseForApp() {
        let panel = NSOpenPanel()
        panel.title = "Choose a macOS Application"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")

        if panel.runModal() == .OK, let url = panel.url,
           let app = InstalledAppsScanner.inspectAppBundle(at: url) {
            selectedApp = app
            if !store.installedApps.contains(where: { $0.path == app.path }) {
                store.installedApps.insert(app, at: 0)
            }
        }
    }
}
