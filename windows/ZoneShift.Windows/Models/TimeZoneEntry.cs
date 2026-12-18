using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;

namespace ZoneShift.Windows.Models;

public enum DayPhase
{
    Dawn,
    Day,
    Evening,
    Night
}

public sealed class TimeZoneEntry
{
    public string WindowsId { get; init; } = string.Empty;
    public string IanaId { get; init; } = string.Empty;
    public string DisplayLabel { get; init; } = string.Empty;
    public string ShortCity { get; init; } = string.Empty;
    public bool IsPreset { get; init; }

    private static readonly (string winId, string label, string city)[] PresetSpecs =
    {
        ("Eastern Standard Time", "US Eastern — New York", "New York"),
        ("Central Standard Time", "US Central — Chicago", "Chicago"),
        ("Pacific Standard Time", "US Pacific — Los Angeles", "Los Angeles"),
        ("GMT Standard Time", "UK — London", "London"),
        ("W. Europe Standard Time", "Central Europe — Berlin", "Berlin"),
        ("Romance Standard Time", "Central Europe — Paris", "Paris"),
        ("Turkey Standard Time", "Turkey — Istanbul", "Istanbul"),
        ("Iran Standard Time", "Iran — Tehran", "Tehran"),
        ("Arabian Standard Time", "UAE — Dubai", "Dubai"),
        ("Singapore Standard Time", "Singapore", "Singapore"),
        ("Tokyo Standard Time", "Japan — Tokyo", "Tokyo"),
        ("AUS Eastern Standard Time", "Australia — Sydney", "Sydney"),
        ("UTC", "UTC — Coordinated Universal Time", "UTC")
    };

    public static IReadOnlyList<TimeZoneEntry> Presets { get; } = BuildPresets();
    public static IReadOnlyList<TimeZoneEntry> AllEntries { get; } = BuildAllEntries();

    private static IReadOnlyList<TimeZoneEntry> BuildPresets()
    {
        var list = new List<TimeZoneEntry>();
        foreach (var (winId, label, city) in PresetSpecs)
        {
            if (TryFindTimeZone(winId) != null)
            {
                list.Add(new TimeZoneEntry
                {
                    WindowsId = winId,
                    IanaId = ToIanaId(winId),
                    DisplayLabel = label,
                    ShortCity = city,
                    IsPreset = true
                });
            }
        }
        return list;
    }

    private static IReadOnlyList<TimeZoneEntry> BuildAllEntries()
    {
        var presetMap = PresetSpecs.ToDictionary(x => x.winId, x => (x.label, x.city), StringComparer.OrdinalIgnoreCase);
        var list = new List<TimeZoneEntry>();
        foreach (var tz in TimeZoneInfo.GetSystemTimeZones())
        {
            var iana = ToIanaId(tz.Id);
            if (presetMap.TryGetValue(tz.Id, out var p))
            {
                list.Add(new TimeZoneEntry
                {
                    WindowsId = tz.Id,
                    IanaId = iana,
                    DisplayLabel = p.label,
                    ShortCity = p.city,
                    IsPreset = true
                });
            }
            else
            {
                var city = iana.Contains('/') ? iana.Split('/').Last().Replace('_', ' ') : tz.Id;
                list.Add(new TimeZoneEntry
                {
                    WindowsId = tz.Id,
                    IanaId = iana,
                    DisplayLabel = tz.DisplayName,
                    ShortCity = city,
                    IsPreset = false
                });
            }
        }
        return list;
    }

    public static TimeZoneEntry ForWindowsId(string windowsId)
    {
        return AllEntries.FirstOrDefault(e => string.Equals(e.WindowsId, windowsId, StringComparison.OrdinalIgnoreCase))
            ?? new TimeZoneEntry
            {
                WindowsId = windowsId,
                IanaId = ToIanaId(windowsId),
                DisplayLabel = windowsId,
                ShortCity = windowsId
            };
    }

    public static TimeZoneInfo? TryFindTimeZone(string windowsId)
    {
        try
        {
            return TimeZoneInfo.FindSystemTimeZoneById(windowsId);
        }
        catch
        {
            return null;
        }
    }

    public static string ToIanaId(string windowsId)
    {
        if (TimeZoneInfo.TryConvertWindowsIdToIanaId(windowsId, out var iana) && !string.IsNullOrEmpty(iana))
        {
            return iana;
        }
        return windowsId;
    }

    public static DateTime ConvertUtc(DateTime utcNow, string windowsId)
    {
        var tz = TryFindTimeZone(windowsId) ?? TimeZoneInfo.Local;
        return TimeZoneInfo.ConvertTimeFromUtc(utcNow, tz);
    }

    public static DayPhase GetDayPhase(DateTime utcNow, string windowsId)
    {
        var local = ConvertUtc(utcNow, windowsId);
        return local.Hour switch
        {
            >= 5 and < 8 => DayPhase.Dawn,
            >= 8 and < 17 => DayPhase.Day,
            >= 17 and < 20 => DayPhase.Evening,
            _ => DayPhase.Night
        };
    }

    public static string FormatTime(DateTime utcNow, string windowsId, bool use24Hour, bool includeSeconds = true)
    {
        var local = ConvertUtc(utcNow, windowsId);
        var fmt = use24Hour
            ? (includeSeconds ? "HH:mm:ss" : "HH:mm")
            : (includeSeconds ? "h:mm:ss tt" : "h:mm tt");
        return local.ToString(fmt, CultureInfo.InvariantCulture);
    }

    public static string FormatDate(DateTime utcNow, string windowsId)
    {
        var local = ConvertUtc(utcNow, windowsId);
        return local.ToString("ddd, MMM d", CultureInfo.InvariantCulture);
    }

    public static string FormatUtcOffset(DateTime utcNow, string windowsId)
    {
        var tz = TryFindTimeZone(windowsId) ?? TimeZoneInfo.Local;
        var offset = tz.GetUtcOffset(utcNow);
        var sign = offset >= TimeSpan.Zero ? "+" : "-";
        var abs = offset.Duration();
        return abs.Minutes == 0 ? $"UTC{sign}{abs.Hours}" : $"UTC{sign}{abs.Hours}:{abs.Minutes:D2}";
    }

    public static string FormatRelativeToSystem(DateTime utcNow, string windowsId)
    {
        var tz = TryFindTimeZone(windowsId) ?? TimeZoneInfo.Local;
        var diff = tz.GetUtcOffset(utcNow) - TimeZoneInfo.Local.GetUtcOffset(utcNow);
        if (diff == TimeSpan.Zero) return "Same as PC";
        var sign = diff > TimeSpan.Zero ? "+" : "-";
        var abs = diff.Duration();
        return abs.Minutes == 0 ? $"{sign}{abs.Hours}h vs PC" : $"{sign}{abs.Hours}h {abs.Minutes}m vs PC";
    }
}
