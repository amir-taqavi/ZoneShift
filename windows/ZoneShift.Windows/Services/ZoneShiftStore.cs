using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows.Media;
using System.Windows.Threading;
using ZoneShift.Windows.Models;

namespace ZoneShift.Windows.Services;

public enum RuleRuntimeKind
{
    NotRunning,
    RunningUnmanaged,
    RunningShifted,
    NeedsRelaunch,
    NeedsRestore,
    Transitioning
}

public sealed record RuleRuntimeState(RuleRuntimeKind Kind, string Label, string? ActiveWindowsTzId = null)
{
    public bool IsRunning => Kind != RuleRuntimeKind.NotRunning;
    public bool IsShifted => Kind is RuleRuntimeKind.RunningShifted or RuleRuntimeKind.NeedsRelaunch or RuleRuntimeKind.NeedsRestore;
}

public sealed class ZoneShiftStore
{
    public AppConfig Config { get; private set; }
    public List<InstalledApp> InstalledApps { get; private set; } = new();
    public string? BannerMessage { get; private set; }
    public bool BannerIsError { get; private set; }

    public event Action? StateChanged;
    public event Action? WidgetConfigChanged;

    private readonly Dictionary<Guid, RuleRuntimeState> _states = new();
    private readonly Dictionary<string, (int Pid, string WindowsTzId)> _managedProcesses = new(StringComparer.OrdinalIgnoreCase);
    private readonly HashSet<string> _inFlight = new(StringComparer.OrdinalIgnoreCase);
    private readonly Dictionary<string, DateTime> _cooldownUntil = new(StringComparer.OrdinalIgnoreCase);
    private readonly Dictionary<string, ImageSource?> _iconCache = new(StringComparer.OrdinalIgnoreCase);
    private readonly DispatcherTimer _monitorTimer;

    public ZoneShiftStore()
    {
        Config = ConfigStore.Load();
        _monitorTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1.5) };
        _monitorTimer.Tick += async (_, _) => await MonitorTickAsync();
        _monitorTimer.Start();

        RefreshStates();
        _ = ScanInstalledAppsAsync();
    }

    public async Task ScanInstalledAppsAsync()
    {
        InstalledApps = await InstalledAppsScanner.ScanAsync();
        StateChanged?.Invoke();
    }

    public ImageSource? GetIcon(string exePath)
    {
        if (_iconCache.TryGetValue(exePath, out var cached)) return cached;
        var img = InstalledAppsScanner.ExtractIcon(exePath);
        _iconCache[exePath] = img;
        return img;
    }

    public void SaveAndNotify(bool notifyWidget = false)
    {
        ConfigStore.Save(Config);
        RefreshStates();
        StateChanged?.Invoke();
        if (notifyWidget)
        {
            WidgetConfigChanged?.Invoke();
        }
    }

    public void AddRule(InstalledApp app, string windowsTzId)
    {
        var existing = Config.Rules.FirstOrDefault(r =>
            string.Equals(r.ExecutablePath, app.ExecutablePath, StringComparison.OrdinalIgnoreCase));
        if (existing != null)
        {
            existing.WindowsTimeZoneId = windowsTzId;
            existing.IsEnabled = true;
            ShowBanner($"Updated {app.Name} to {TimeZoneEntry.ForWindowsId(windowsTzId).DisplayLabel}.");
        }
        else
        {
            Config.Rules.Add(new AppRule
            {
                AppName = app.Name,
                ExecutablePath = app.ExecutablePath,
                WindowsTimeZoneId = windowsTzId,
                IsEnabled = true,
                AutoWatch = true,
                LaunchMode = WindowsLaunchMode.HookAndEnv
            });
            ShowBanner($"Added {app.Name}. Click Launch or Relaunch to apply.");
        }
        SaveAndNotify(notifyWidget: true);
    }

    public void RemoveRule(AppRule rule)
    {
        Config.Rules.RemoveAll(r => r.Id == rule.Id);
        _states.Remove(rule.Id);
        ShowBanner($"Removed {rule.AppName}.");
        SaveAndNotify(notifyWidget: true);
    }

    public void UpdateTimeZone(Guid ruleId, string windowsTzId)
    {
        var rule = Config.Rules.FirstOrDefault(r => r.Id == ruleId);
        if (rule == null) return;
        rule.WindowsTimeZoneId = windowsTzId;
        rule.IsEnabled = true;
        SaveAndNotify(notifyWidget: true);
    }

    public void SetEnabled(Guid ruleId, bool enabled)
    {
        var rule = Config.Rules.FirstOrDefault(r => r.Id == ruleId);
        if (rule == null) return;
        rule.IsEnabled = enabled;
        SaveAndNotify(notifyWidget: true);
    }

    public void SetAutoWatch(Guid ruleId, bool enabled)
    {
        var rule = Config.Rules.FirstOrDefault(r => r.Id == ruleId);
        if (rule == null) return;
        rule.AutoWatch = enabled;
        SaveAndNotify();
    }

    public void SetLaunchMode(Guid ruleId, WindowsLaunchMode mode)
    {
        var rule = Config.Rules.FirstOrDefault(r => r.Id == ruleId);
        if (rule == null) return;
        rule.LaunchMode = mode;
        SaveAndNotify();
    }

    public RuleRuntimeState GetState(AppRule rule)
    {
        return _states.TryGetValue(rule.Id, out var state)
            ? state
            : new RuleRuntimeState(RuleRuntimeKind.NotRunning, "Not Running");
    }

    public int ActiveShiftedCount => Config.Rules.Count(r => GetState(r).IsShifted);
    public bool HasAnyEnabledRule => Config.Rules.Any(r => r.IsEnabled);

    public async Task LaunchOrRelaunchAsync(AppRule rule)
    {
        if (!File.Exists(rule.ExecutablePath))
        {
            ShowBanner($"Executable not found: {rule.ExecutablePath}", isError: true);
            return;
        }

        if (!rule.IsEnabled)
        {
            rule.IsEnabled = true;
            ConfigStore.Save(Config);
        }

        var key = rule.ProcessName;
        _inFlight.Add(key);
        _cooldownUntil[key] = DateTime.UtcNow.AddSeconds(10);
        _states[rule.Id] = new RuleRuntimeState(RuleRuntimeKind.Transitioning, "Relaunching...");
        StateChanged?.Invoke();

        try
        {
            var running = FindRunningProcesses(rule);
            if (running.Count > 0)
            {
                await TerminateProcessesAsync(running);
                await Task.Delay(350);
            }

            int pid = rule.LaunchMode == WindowsLaunchMode.HookAndEnv
                ? ProcessInjector.LaunchWithHook(rule.ExecutablePath, rule.WindowsTimeZoneId, rule.IanaTimeZoneId)
                : ProcessInjector.LaunchNormal(rule.ExecutablePath, rule.IanaTimeZoneId);

            _managedProcesses[key] = (pid, rule.WindowsTimeZoneId);
            ShowBanner($"{rule.AppName} launched with {TimeZoneEntry.ForWindowsId(rule.WindowsTimeZoneId).DisplayLabel}.");
        }
        catch (Exception ex)
        {
            ShowBanner($"Failed to launch {rule.AppName}: {ex.Message}", isError: true);
        }
        finally
        {
            _inFlight.Remove(key);
            _cooldownUntil[key] = DateTime.UtcNow.AddSeconds(8);
            RefreshStates();
            StateChanged?.Invoke();
            WidgetConfigChanged?.Invoke();
        }
    }

    public async Task RestoreToSystemTimeAsync(AppRule rule, bool disableRule = true)
    {
        if (disableRule)
        {
            rule.IsEnabled = false;
            ConfigStore.Save(Config);
        }

        var key = rule.ProcessName;
        var running = FindRunningProcesses(rule);
        if (running.Count == 0)
        {
            _managedProcesses.Remove(key);
            RefreshStates();
            ShowBanner($"{rule.AppName} reset to Windows system time.");
            StateChanged?.Invoke();
            WidgetConfigChanged?.Invoke();
            return;
        }

        _inFlight.Add(key);
        _cooldownUntil[key] = DateTime.UtcNow.AddSeconds(10);
        _states[rule.Id] = new RuleRuntimeState(RuleRuntimeKind.Transitioning, "Restoring PC Time...");
        StateChanged?.Invoke();

        try
        {
            await TerminateProcessesAsync(running);
            _managedProcesses.Remove(key);
            await Task.Delay(350);

            if (File.Exists(rule.ExecutablePath))
            {
                ProcessInjector.LaunchNormal(rule.ExecutablePath, ianaTimeZoneId: null);
            }
            ShowBanner($"{rule.AppName} restored to Windows system time.");
        }
        catch (Exception ex)
        {
            ShowBanner($"Error restoring {rule.AppName}: {ex.Message}", isError: true);
        }
        finally
        {
            _inFlight.Remove(key);
            _cooldownUntil[key] = DateTime.UtcNow.AddSeconds(8);
            RefreshStates();
            StateChanged?.Invoke();
            WidgetConfigChanged?.Invoke();
        }
    }

    public async Task PauseAndRestoreAllRunningAsync()
    {
        Config.GlobalAutoWatch = false;
        foreach (var r in Config.Rules)
        {
            r.IsEnabled = false;
        }
        ConfigStore.Save(Config);

        var shifted = Config.Rules.Where(r => GetState(r).IsShifted).ToList();
        foreach (var rule in shifted)
        {
            await RestoreToSystemTimeAsync(rule, disableRule: true);
        }

        _managedProcesses.Clear();
        RefreshStates();
        ShowBanner(shifted.Count > 0
            ? $"Paused all overrides and restored {shifted.Count} running app(s) to PC time."
            : "Paused all overrides and disabled Auto-Watch.");
        StateChanged?.Invoke();
        WidgetConfigChanged?.Invoke();
    }

    public async Task ResetEverythingToFactoryAsync()
    {
        await PauseAndRestoreAllRunningAsync();
        Config.Rules.Clear();
        _states.Clear();
        ConfigStore.Save(Config);
        ShowBanner("Zero-out complete: all rules cleared and apps restored to Windows system time.");
        StateChanged?.Invoke();
        WidgetConfigChanged?.Invoke();
    }

    public async Task<(string SystemOutput, string ShiftedOutput)> RunSelfTestAsync(string targetWindowsTzId)
    {
        return await Task.Run(() =>
        {
            var nowUtc = DateTime.UtcNow;
            var sysOut = $"{TimeZoneInfo.Local.Id} — {TimeZoneInfo.ConvertTimeFromUtc(nowUtc, TimeZoneInfo.Local):yyyy-MM-dd HH:mm:ss}";

            var verifyExe = Path.Combine(AppContext.BaseDirectory, "tz_verify.exe");
            if (File.Exists(verifyExe) && File.Exists(ProcessInjector.HookDllPath))
            {
                try
                {
                    var injectCli = Path.Combine(AppContext.BaseDirectory, "tz_inject_test.exe");
                    if (File.Exists(injectCli))
                    {
                        var psi = new ProcessStartInfo
                        {
                            FileName = injectCli,
                            Arguments = $"\"{verifyExe}\" \"{ProcessInjector.HookDllPath}\" \"{targetWindowsTzId}\"",
                            RedirectStandardOutput = true,
                            UseShellExecute = false,
                            CreateNoWindow = true
                        };
                        using var p = Process.Start(psi);
                        var output = p?.StandardOutput.ReadToEnd()?.Trim();
                        p?.WaitForExit(5000);
                        if (!string.IsNullOrWhiteSpace(output))
                        {
                            return (sysOut, output);
                        }
                    }
                }
                catch (Exception ex)
                {
                    return (sysOut, $"Hook test error: {ex.Message}");
                }
            }

            var target = TimeZoneEntry.ConvertUtc(nowUtc, targetWindowsTzId);
            var hookStatus = File.Exists(ProcessInjector.HookDllPath) ? "Hook DLL ready" : "Hook DLL missing";
            return (sysOut, $"{targetWindowsTzId} — {target:yyyy-MM-dd HH:mm:ss} ({hookStatus})");
        });
    }

    private async Task MonitorTickAsync()
    {
        RefreshStates();

        if (Config.GlobalAutoWatch)
        {
            foreach (var rule in Config.Rules.ToList())
            {
                if (!rule.IsEnabled || !rule.AutoWatch) continue;
                var key = rule.ProcessName;
                if (_inFlight.Contains(key)) continue;
                if (_cooldownUntil.TryGetValue(key, out var until) && DateTime.UtcNow < until) continue;

                var state = GetState(rule);
                if (state.Kind == RuleRuntimeKind.RunningUnmanaged)
                {
                    await LaunchOrRelaunchAsync(rule);
                }
            }
        }

        StateChanged?.Invoke();
    }

    public void RefreshStates()
    {
        foreach (var rule in Config.Rules)
        {
            var key = rule.ProcessName;
            if (_inFlight.Contains(key)) continue;

            var running = FindRunningProcesses(rule);
            if (running.Count == 0)
            {
                _managedProcesses.Remove(key);
                _states[rule.Id] = new RuleRuntimeState(RuleRuntimeKind.NotRunning, "Not Running");
                continue;
            }

            if (_managedProcesses.TryGetValue(key, out var managed) &&
                running.Any(p => p.Id == managed.Pid))
            {
                var shortTz = TimeZoneEntry.ForWindowsId(managed.WindowsTzId).ShortCity;
                if (!rule.IsEnabled)
                {
                    _states[rule.Id] = new RuleRuntimeState(RuleRuntimeKind.NeedsRestore, $"Still on {shortTz} · Reset", managed.WindowsTzId);
                }
                else if (!string.Equals(managed.WindowsTzId, rule.WindowsTimeZoneId, StringComparison.OrdinalIgnoreCase))
                {
                    var targetShort = TimeZoneEntry.ForWindowsId(rule.WindowsTimeZoneId).ShortCity;
                    _states[rule.Id] = new RuleRuntimeState(RuleRuntimeKind.NeedsRelaunch, $"Relaunch ({shortTz} → {targetShort})", managed.WindowsTzId);
                }
                else
                {
                    _states[rule.Id] = new RuleRuntimeState(RuleRuntimeKind.RunningShifted, $"Active · {shortTz}", managed.WindowsTzId);
                }
            }
            else
            {
                _managedProcesses.Remove(key);
                _states[rule.Id] = new RuleRuntimeState(RuleRuntimeKind.RunningUnmanaged, "Running (PC Time)");
            }
        }
    }

    private static List<Process> FindRunningProcesses(AppRule rule)
    {
        var list = new List<Process>();
        try
        {
            foreach (var p in Process.GetProcessesByName(rule.ProcessName))
            {
                try
                {
                    if (!p.HasExited)
                    {
                        list.Add(p);
                    }
                }
                catch
                {
                    // Ignore inaccessible processes
                }
            }
        }
        catch
        {
            // Ignore
        }
        return list;
    }

    private static async Task TerminateProcessesAsync(List<Process> processes)
    {
        foreach (var p in processes)
        {
            try
            {
                if (!p.HasExited)
                {
                    p.CloseMainWindow();
                }
            }
            catch { }
        }

        // Wait up to 3 seconds for graceful close
        for (int i = 0; i < 30; i++)
        {
            if (processes.All(p => { try { return p.HasExited; } catch { return true; } }))
            {
                return;
            }
            await Task.Delay(100);
        }

        foreach (var p in processes)
        {
            try
            {
                if (!p.HasExited)
                {
                    p.Kill(entireProcessTree: true);
                }
            }
            catch { }
        }
    }

    public void ShowBanner(string message, bool isError = false)
    {
        BannerMessage = message;
        BannerIsError = isError;
        StateChanged?.Invoke();
    }

    public void DismissBanner()
    {
        BannerMessage = null;
        BannerIsError = false;
        StateChanged?.Invoke();
    }
}
