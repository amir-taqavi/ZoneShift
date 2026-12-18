import SwiftUI

struct TimeZonePickerSheet: View {
    let title: String
    let currentTimeZoneID: String
    let use24Hour: Bool
    let onSelect: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText: String = ""

    private var filteredPresets: [TimeZoneEntry] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return TimeZoneEntry.presets }
        return TimeZoneEntry.presets.filter { matches($0, query: q) }
    }

    private var filteredAll: [TimeZoneEntry] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return TimeZoneEntry.allEntries }
        return TimeZoneEntry.allEntries.filter { matches($0, query: q) }
    }

    private func matches(_ entry: TimeZoneEntry, query: String) -> Bool {
        entry.identifier.lowercased().contains(query)
            || entry.displayLabel.lowercased().contains(query)
            || entry.cityName.lowercased().contains(query)
            || entry.regionName.lowercased().contains(query)
            || TimeZoneEntry.abbreviation(for: entry.identifier).lowercased().contains(query)
            || TimeZoneEntry.utcOffsetString(for: entry.identifier).lowercased().contains(query)
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { timeline in
            let now = timeline.date
            ZStack {
                AmbientGlassBackdrop(now: now)

                VStack(spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title)
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                            Text("Mac System: \(TimeZone.autoupdatingCurrent.identifier) (\(TimeZoneEntry.utcOffsetString(for: TimeZone.autoupdatingCurrent.identifier, at: now)))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Cancel") { dismiss() }
                            .appleGlassButton(prominent: false)
                            .keyboardShortcut(.cancelAction)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 16)

                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        TextField("Search city, country, or zone (New York, Berlin, Dubai, Tehran)...", text: $searchText)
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

                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 8) {
                            if !filteredPresets.isEmpty {
                                Text("POPULAR REGIONS")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 6)
                                    .padding(.top, 4)

                                ForEach(filteredPresets) { entry in
                                    timeZoneRow(entry, now: now)
                                }
                            }

                            Text(searchText.isEmpty ? "ALL IANA TIME ZONES (\(filteredAll.count))" : "MATCHING TIME ZONES (\(filteredAll.count))")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.top, 10)

                            ForEach(filteredAll) { entry in
                                timeZoneRow(entry, now: now)
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.bottom, 18)
                    }
                }
            }
        }
        .frame(width: 540, height: 560)
    }

    @ViewBuilder
    private func timeZoneRow(_ entry: TimeZoneEntry, now: Date) -> some View {
        let isSelected = entry.identifier == currentTimeZoneID
        let phase = DayPhase.forDate(now, in: entry.identifier)

        Button {
            onSelect(entry.identifier)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: phase.symbolName)
                    .font(.subheadline)
                    .foregroundStyle(phase.accentColor)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(entry.displayLabel)
                            .font(.subheadline.weight(isSelected ? .bold : .semibold))
                            .foregroundStyle(.primary)
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.blue)
                                .font(.caption)
                        }
                    }
                    Text("\(entry.identifier) · \(TimeZoneEntry.utcOffsetString(for: entry.identifier, at: now)) · \(TimeZoneEntry.relativeOffsetToSystem(for: entry.identifier, at: now))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(TimeZoneEntry.formattedTime(for: entry.identifier, at: now, use24Hour: use24Hour, includeSeconds: false))
                        .font(.system(.body, design: .rounded).monospacedDigit().weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(TimeZoneEntry.formattedDate(for: entry.identifier, at: now))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .liquidGlassCard(
                cornerRadius: 14,
                tint: isSelected ? Color.accentColor.opacity(0.14) : nil,
                interactive: true
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
