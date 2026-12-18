using System;
using System.Collections.Generic;
using System.Text.Json.Serialization;

namespace ZoneShift.Windows.Models;

[JsonConverter(typeof(JsonStringEnumConverter))]
public enum WindowsLaunchMode
{
    HookAndEnv,
    EnvOnly
}

[JsonConverter(typeof(JsonStringEnumConverter))]
public enum WidgetPinMode
{
    Desktop,
    Floating
}

[JsonConverter(typeof(JsonStringEnumConverter))]
public enum WidgetSizeMode
{
    Compact,
    Expanded
}

public sealed class AppRule
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public string AppName { get; set; } = string.Empty;
    public string ExecutablePath { get; set; } = string.Empty;
    public string WindowsTimeZoneId { get; set; } = "Eastern Standard Time";
    public bool IsEnabled { get; set; } = true;
    public bool AutoWatch { get; set; } = true;
    public WindowsLaunchMode LaunchMode { get; set; } = WindowsLaunchMode.HookAndEnv;

    [JsonIgnore]
    public string ProcessName => System.IO.Path.GetFileNameWithoutExtension(ExecutablePath);

    [JsonIgnore]
    public string IanaTimeZoneId => TimeZoneEntry.ToIanaId(WindowsTimeZoneId);
}

public sealed class AppConfig
{
    public List<AppRule> Rules { get; set; } = new();
    public bool GlobalAutoWatch { get; set; } = false;
    public bool ShowDesktopWidget { get; set; } = false;
    public WidgetPinMode WidgetPinMode { get; set; } = WidgetPinMode.Desktop;
    public WidgetSizeMode WidgetSizeMode { get; set; } = WidgetSizeMode.Expanded;
    public double? WidgetLeft { get; set; }
    public double? WidgetTop { get; set; }
    public bool Use24HourClock { get; set; } = false;
}
