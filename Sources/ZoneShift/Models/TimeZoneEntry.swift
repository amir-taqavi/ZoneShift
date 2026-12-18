import Foundation

struct TimeZoneEntry: Identifiable, Hashable, Sendable {
    let identifier: String
    let cityName: String
    let regionName: String
    let displayLabel: String
    let isPreset: Bool

    var id: String { identifier }

    var timeZone: TimeZone {
        TimeZone(identifier: identifier) ?? .current
    }

    static let presetIdentifiers: [(id: String, label: String)] = [
        ("America/New_York", "US Eastern — New York"),
        ("America/Chicago", "US Central — Chicago"),
        ("America/Los_Angeles", "US Pacific — Los Angeles"),
        ("Europe/London", "UK — London"),
        ("Europe/Berlin", "Central Europe — Berlin"),
        ("Europe/Paris", "Central Europe — Paris"),
        ("Europe/Amsterdam", "Central Europe — Amsterdam"),
        ("Europe/Istanbul", "Turkey — Istanbul"),
        ("Asia/Tehran", "Iran — Tehran"),
        ("Asia/Dubai", "UAE — Dubai"),
        ("Asia/Singapore", "Singapore"),
        ("Asia/Tokyo", "Japan — Tokyo"),
        ("Australia/Sydney", "Australia — Sydney"),
        ("UTC", "UTC — Coordinated Universal Time")
    ]

    static let presets: [TimeZoneEntry] = presetIdentifiers.map { item in
        let parts = item.id.split(separator: "/")
        let region = parts.count > 1 ? String(parts[0]).replacingOccurrences(of: "_", with: " ") : "Global"
        let city = (parts.last.map(String.init) ?? item.id).replacingOccurrences(of: "_", with: " ")
        return TimeZoneEntry(
            identifier: item.id,
            cityName: city,
            regionName: region,
            displayLabel: item.label,
            isPreset: true
        )
    }

    static let allEntries: [TimeZoneEntry] = {
        let presetMap = Dictionary(uniqueKeysWithValues: presetIdentifiers.map { ($0.id, $0.label) })
        return TimeZone.knownTimeZoneIdentifiers.sorted().map { identifier in
            let parts = identifier.split(separator: "/")
            let region = parts.count > 1 ? String(parts[0]).replacingOccurrences(of: "_", with: " ") : "Global"
            let city = (parts.last.map(String.init) ?? identifier).replacingOccurrences(of: "_", with: " ")
            let label = presetMap[identifier] ?? (parts.count > 1 ? "\(city) — \(region)" : identifier)
            return TimeZoneEntry(
                identifier: identifier,
                cityName: city,
                regionName: region,
                displayLabel: label,
                isPreset: presetMap[identifier] != nil
            )
        }
    }()

    static func entry(for identifier: String) -> TimeZoneEntry {
        if let match = allEntries.first(where: { $0.identifier == identifier }) {
            return match
        }
        let parts = identifier.split(separator: "/")
        let region = parts.count > 1 ? String(parts[0]).replacingOccurrences(of: "_", with: " ") : "Global"
        let city = (parts.last.map(String.init) ?? identifier).replacingOccurrences(of: "_", with: " ")
        return TimeZoneEntry(
            identifier: identifier,
            cityName: city,
            regionName: region,
            displayLabel: parts.count > 1 ? "\(city) — \(region)" : identifier,
            isPreset: false
        )
    }

    static func formattedTime(for tzID: String, at date: Date, use24Hour: Bool, includeSeconds: Bool = true) -> String {
        let tz = TimeZone(identifier: tzID) ?? .current
        let formatter = DateFormatter()
        formatter.timeZone = tz
        formatter.locale = Locale(identifier: "en_US_POSIX")
        if use24Hour {
            formatter.dateFormat = includeSeconds ? "HH:mm:ss" : "HH:mm"
        } else {
            formatter.dateFormat = includeSeconds ? "h:mm:ss a" : "h:mm a"
        }
        return formatter.string(from: date)
    }

    static func formattedDate(for tzID: String, at date: Date) -> String {
        let tz = TimeZone(identifier: tzID) ?? .current
        let formatter = DateFormatter()
        formatter.timeZone = tz
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateFormat = "EEE, MMM d"
        return formatter.string(from: date)
    }

    static func utcOffsetString(for tzID: String, at date: Date = Date()) -> String {
        let tz = TimeZone(identifier: tzID) ?? .current
        let seconds = tz.secondsFromGMT(for: date)
        let sign = seconds >= 0 ? "+" : "-"
        let absSeconds = abs(seconds)
        let hours = absSeconds / 3600
        let minutes = (absSeconds % 3600) / 60
        if minutes == 0 {
            return "UTC\(sign)\(hours)"
        }
        return String(format: "UTC%@%d:%02d", sign, hours, minutes)
    }

    static func abbreviation(for tzID: String, at date: Date = Date()) -> String {
        let tz = TimeZone(identifier: tzID) ?? .current
        return tz.abbreviation(for: date) ?? utcOffsetString(for: tzID, at: date)
    }

    static func relativeOffsetToSystem(for tzID: String, at date: Date = Date()) -> String {
        let target = TimeZone(identifier: tzID) ?? .current
        let system = TimeZone.autoupdatingCurrent
        let diffSeconds = target.secondsFromGMT(for: date) - system.secondsFromGMT(for: date)
        if diffSeconds == 0 {
            return "Same as Mac"
        }
        let sign = diffSeconds > 0 ? "+" : "-"
        let absSec = abs(diffSeconds)
        let hours = absSec / 3600
        let mins = (absSec % 3600) / 60
        if mins == 0 {
            return "\(sign)\(hours)h vs Mac"
        }
        return "\(sign)\(hours)h \(mins)m vs Mac"
    }
}
