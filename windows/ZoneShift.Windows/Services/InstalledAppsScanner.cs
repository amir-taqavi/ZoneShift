using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using ZoneShift.Windows.Models;

namespace ZoneShift.Windows.Services;

public static class InstalledAppsScanner
{
    public static Task<List<InstalledApp>> ScanAsync()
    {
        return Task.Run(ScanSync);
    }

    private static List<InstalledApp> ScanSync()
    {
        var results = new Dictionary<string, InstalledApp>(StringComparer.OrdinalIgnoreCase);
        var selfExe = Environment.ProcessPath ?? string.Empty;

        // 1. Scan well-known desktop app install locations first
        var localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        var appData = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
        var progFiles = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);
        var progFiles86 = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86);

        var knownPaths = new (string name, string path)[]
        {
            ("Telegram Desktop", Path.Combine(appData, "Telegram Desktop", "Telegram.exe")),
            ("Google Chrome", Path.Combine(progFiles, "Google", "Chrome", "Application", "chrome.exe")),
            ("Google Chrome", Path.Combine(progFiles86, "Google", "Chrome", "Application", "chrome.exe")),
            ("Microsoft Edge", Path.Combine(progFiles86, "Microsoft", "Edge", "Application", "msedge.exe")),
            ("Mozilla Firefox", Path.Combine(progFiles, "Mozilla Firefox", "firefox.exe")),
            ("Brave Browser", Path.Combine(progFiles, "BraveSoftware", "Brave-Browser", "Application", "brave.exe")),
            ("Visual Studio Code", Path.Combine(localAppData, "Programs", "Microsoft VS Code", "Code.exe")),
            ("Slack", Path.Combine(localAppData, "slack", "slack.exe")),
            ("Discord", Path.Combine(localAppData, "Discord", "Update.exe")),
            ("Notion", Path.Combine(localAppData, "Programs", "Notion", "Notion.exe"))
        };

        foreach (var (name, path) in knownPaths)
        {
            if (File.Exists(path) && !string.Equals(path, selfExe, StringComparison.OrdinalIgnoreCase))
            {
                results.TryAdd(path, new InstalledApp
                {
                    Name = name,
                    ExecutablePath = path,
                    Source = "Detected"
                });
            }
        }

        // 2. Scan Start Menu shortcuts (.lnk)
        var startDirs = new[]
        {
            Environment.GetFolderPath(Environment.SpecialFolder.CommonStartMenu),
            Environment.GetFolderPath(Environment.SpecialFolder.StartMenu)
        };

        object? shell = null;
        try
        {
            var shellType = Type.GetTypeFromProgID("WScript.Shell");
            if (shellType != null)
            {
                shell = Activator.CreateInstance(shellType);
            }
        }
        catch
        {
            shell = null;
        }

        if (shell != null)
        {
            foreach (var dir in startDirs)
            {
                if (string.IsNullOrEmpty(dir) || !Directory.Exists(dir)) continue;
                IEnumerable<string> lnkFiles;
                try
                {
                    lnkFiles = Directory.EnumerateFiles(dir, "*.lnk", SearchOption.AllDirectories);
                }
                catch
                {
                    continue;
                }

                foreach (var lnk in lnkFiles)
                {
                    try
                    {
                        dynamic shortcut = shell.GetType().InvokeMember(
                            "CreateShortcut",
                            System.Reflection.BindingFlags.InvokeMethod,
                            null,
                            shell,
                            new object[] { lnk })!;
                        string target = shortcut.TargetPath as string ?? string.Empty;
                        if (string.IsNullOrWhiteSpace(target) ||
                            !target.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) ||
                            !File.Exists(target))
                        {
                            continue;
                        }

                        var fileName = Path.GetFileName(target).ToLowerInvariant();
                        if (fileName.Contains("unins") || fileName.Contains("setup") || fileName.Contains("update") ||
                            string.Equals(target, selfExe, StringComparison.OrdinalIgnoreCase))
                        {
                            continue;
                        }

                        var displayName = Path.GetFileNameWithoutExtension(lnk);
                        if (displayName.Contains("ZoneShift", StringComparison.OrdinalIgnoreCase)) continue;

                        results.TryAdd(target, new InstalledApp
                        {
                            Name = displayName,
                            ExecutablePath = target,
                            Source = "Start Menu"
                        });
                    }
                    catch
                    {
                        // Ignore unreadable shortcuts
                    }
                }
            }
        }

        return results.Values
            .OrderBy(a => a.Name, StringComparer.OrdinalIgnoreCase)
            .ToList();
    }

    public static ImageSource? ExtractIcon(string executablePath)
    {
        try
        {
            if (!File.Exists(executablePath)) return null;
            using var icon = Icon.ExtractAssociatedIcon(executablePath);
            if (icon == null) return null;
            var bmp = Imaging.CreateBitmapSourceFromHIcon(
                icon.Handle,
                Int32Rect.Empty,
                BitmapSizeOptions.FromWidthAndHeight(48, 48));
            bmp.Freeze();
            return bmp;
        }
        catch
        {
            return null;
        }
    }
}
