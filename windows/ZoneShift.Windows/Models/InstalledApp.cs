namespace ZoneShift.Windows.Models;

public sealed class InstalledApp
{
    public string Name { get; init; } = string.Empty;
    public string ExecutablePath { get; init; } = string.Empty;
    public string Source { get; init; } = string.Empty;
}
