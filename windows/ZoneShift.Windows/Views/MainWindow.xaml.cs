using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Shapes;
using System.Windows.Threading;
using ZoneShift.Windows.Controls;
using ZoneShift.Windows.Models;
using ZoneShift.Windows.Services;

namespace ZoneShift.Windows.Views;

public partial class MainWindow : Window
{
    private readonly ZoneShiftStore _store;
    private readonly Action _showMainWindow;
    private readonly Action _syncWidget;
    private readonly DispatcherTimer _clockTimer;
    private string _searchFilter = string.Empty;

    public MainWindow(ZoneShiftStore store, Action showMainWindow, Action syncWidget)
    {
        InitializeComponent();
        _store = store;
        _showMainWindow = showMainWindow;
        _syncWidget = syncWidget;

        SourceInitialized += (_, _) => DwmGlassHelper.ApplyDarkMica(this, useAcrylic: false);
        _store.StateChanged += () => Dispatcher.Invoke(RebuildUI);

        _clockTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        _clockTimer.Tick += (_, _) => RefreshClocksOnly();
        _clockTimer.Start();

        RebuildUI();
    }

    private void RefreshClocksOnly()
    {
        var utcNow = DateTime.UtcNow;
        var sysTz = TimeZoneInfo.Local.Id;
        SystemAnalogClock.WindowsTimeZoneId = sysTz;
        SystemAnalogClock.UtcTime = utcNow;
        SystemTimeText.Text = TimeZoneEntry.FormatTime(utcNow, sysTz, _store.Config.Use24HourClock, includeSeconds: true);
        SystemMetaText.Text = $"{TimeZoneEntry.ForWindowsId(sysTz).DisplayLabel}  ·  {TimeZoneEntry.FormatUtcOffset(utcNow, sysTz)}  ·  {TimeZoneEntry.FormatDate(utcNow, sysTz)}";

        foreach (var child in RulesPanel.Children)
        {
            if (child is Border card && card.Tag is RuleCardClockRefs refs)
            {
                var tz = refs.Rule.IsEnabled ? refs.Rule.WindowsTimeZoneId : sysTz;
                refs.AnalogClock.WindowsTimeZoneId = tz;
                refs.AnalogClock.UtcTime = utcNow;
                refs.DigitalTime.Text = TimeZoneEntry.FormatTime(utcNow, tz, _store.Config.Use24HourClock, includeSeconds: true);
                refs.DateLabel.Text = $"{TimeZoneEntry.FormatDate(utcNow, tz)}  ·  {TimeZoneEntry.FormatUtcOffset(utcNow, tz)}";
            }
        }
    }

    private void RebuildUI()
    {
        var utcNow = DateTime.UtcNow;
        var sysTz = TimeZoneInfo.Local.Id;

        AutoWatchDot.Foreground = _store.Config.GlobalAutoWatch
            ? new SolidColorBrush(Color.FromRgb(129, 140, 248))
            : new SolidColorBrush(Color.FromRgb(142, 155, 179));

        WidgetBtnText.Text = _store.Config.ShowDesktopWidget ? "Widget ●" : "Widget";

        int active = _store.ActiveShiftedCount;
        ShiftedCountText.Text = $"● {active} Shifted";
        ShiftedCountText.Foreground = active > 0
            ? new SolidColorBrush(Color.FromRgb(74, 222, 128))
            : new SolidColorBrush(Color.FromRgb(148, 163, 184));
        RuleCountText.Text = $"{_store.Config.Rules.Count} App{(_store.Config.Rules.Count == 1 ? "" : "s")} Configured";

        if (!string.IsNullOrWhiteSpace(_store.BannerMessage))
        {
            BannerText.Text = _store.BannerMessage;
            BannerIcon.Text = _store.BannerIsError ? "⚠" : "✓";
            BannerIcon.Foreground = _store.BannerIsError
                ? new SolidColorBrush(Color.FromRgb(251, 146, 60))
                : new SolidColorBrush(Color.FromRgb(74, 222, 128));
            BannerBorder.Visibility = Visibility.Visible;
        }
        else
        {
            BannerBorder.Visibility = Visibility.Collapsed;
        }

        SearchBarBorder.Visibility = _store.Config.Rules.Count > 2 ? Visibility.Visible : Visibility.Collapsed;

        if (_store.Config.Rules.Count == 0)
        {
            RulesScroll.Visibility = Visibility.Collapsed;
            EmptyStateCard.Visibility = Visibility.Visible;
            PopulateQuickAddSuggestions();
        }
        else
        {
            EmptyStateCard.Visibility = Visibility.Collapsed;
            RulesScroll.Visibility = Visibility.Visible;

            RulesPanel.Children.Clear();
            var filtered = _store.Config.Rules.Where(MatchesSearch).ToList();
            foreach (var rule in filtered)
            {
                RulesPanel.Children.Add(BuildRuleCard(rule, utcNow));
            }
        }

        RefreshClocksOnly();
    }

    private bool MatchesSearch(AppRule rule)
    {
        if (string.IsNullOrWhiteSpace(_searchFilter)) return true;
        var q = _searchFilter.Trim();
        var tzLabel = TimeZoneEntry.ForWindowsId(rule.WindowsTimeZoneId).DisplayLabel;
        return rule.AppName.Contains(q, StringComparison.OrdinalIgnoreCase)
            || rule.WindowsTimeZoneId.Contains(q, StringComparison.OrdinalIgnoreCase)
            || tzLabel.Contains(q, StringComparison.OrdinalIgnoreCase);
    }

    private void PopulateQuickAddSuggestions()
    {
        QuickAddPanel.Children.Clear();
        var suggestions = new (string keyword, string tzId, string badge)[]
        {
            ("telegram", "Eastern Standard Time", "US East"),
            ("chrome", "W. Europe Standard Time", "Europe"),
            ("firefox", "GMT Standard Time", "London"),
            ("code", "Arabian Standard Time", "Dubai"),
            ("slack", "Pacific Standard Time", "US West")
        };

        int count = 0;
        foreach (var (keyword, tzId, badge) in suggestions)
        {
            var match = _store.InstalledApps.FirstOrDefault(a => a.Name.Contains(keyword, StringComparison.OrdinalIgnoreCase));
            if (match == null) continue;

            var btn = new Button
            {
                Style = (Style)FindResource("GlassButton"),
                Margin = new Thickness(4),
                Content = $"{match.Name} · {badge}"
            };
            var captured = match;
            var capturedTz = tzId;
            btn.Click += (_, _) => _store.AddRule(captured, capturedTz);
            QuickAddPanel.Children.Add(btn);
            count++;
            if (count >= 4) break;
        }

        QuickAddHeading.Visibility = count > 0 ? Visibility.Visible : Visibility.Collapsed;
    }

    private Border BuildRuleCard(AppRule rule, DateTime utcNow)
    {
        var state = _store.GetState(rule);
        var effectiveTz = rule.IsEnabled ? rule.WindowsTimeZoneId : TimeZoneInfo.Local.Id;
        var phase = TimeZoneEntry.GetDayPhase(utcNow, effectiveTz);

        Color statusColor = state.Kind switch
        {
            RuleRuntimeKind.RunningShifted => Color.FromRgb(74, 222, 128),
            RuleRuntimeKind.RunningUnmanaged => Color.FromRgb(56, 189, 248),
            RuleRuntimeKind.NeedsRelaunch or RuleRuntimeKind.NeedsRestore => Color.FromRgb(251, 146, 60),
            RuleRuntimeKind.Transitioning => Color.FromRgb(192, 132, 252),
            _ => Color.FromRgb(148, 163, 184)
        };

        var card = new Border
        {
            Margin = new Thickness(0, 0, 0, 10),
            Padding = new Thickness(16, 13, 16, 13),
            CornerRadius = new CornerRadius(20),
            Background = new SolidColorBrush(Color.FromArgb(36, 255, 255, 255)),
            BorderBrush = new SolidColorBrush(state.Kind == RuleRuntimeKind.RunningShifted
                ? Color.FromArgb(110, 74, 222, 128)
                : Color.FromArgb(55, 255, 255, 255)),
            BorderThickness = new Thickness(1)
        };

        var grid = new Grid();
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        // Icon + status dot
        var iconContainer = new Grid { Width = 46, Height = 46, Margin = new Thickness(0, 0, 14, 0) };
        var iconImg = _store.GetIcon(rule.ExecutablePath);
        if (iconImg != null)
        {
            iconContainer.Children.Add(new Image
            {
                Source = iconImg,
                Width = 42,
                Height = 42,
                Opacity = rule.IsEnabled ? 1.0 : 0.45
            });
        }
        else
        {
            iconContainer.Children.Add(new TextBlock
            {
                Text = "❖",
                FontSize = 26,
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center
            });
        }
        iconContainer.Children.Add(new Ellipse
        {
            Width = 11,
            Height = 11,
            Fill = new SolidColorBrush(statusColor),
            Stroke = Brushes.White,
            StrokeThickness = 1.6,
            HorizontalAlignment = HorizontalAlignment.Right,
            VerticalAlignment = VerticalAlignment.Bottom
        });
        Grid.SetColumn(iconContainer, 0);
        grid.Children.Add(iconContainer);

        // Info + TZ pill
        var infoStack = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
        var titleRow = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 0, 0, 6) };
        titleRow.Children.Add(new TextBlock
        {
            Text = rule.AppName,
            FontSize = 15,
            FontWeight = FontWeights.SemiBold,
            Foreground = rule.IsEnabled ? Brushes.White : new SolidColorBrush(Color.FromRgb(148, 163, 184)),
            VerticalAlignment = VerticalAlignment.Center
        });

        var statusPill = new Border
        {
            Margin = new Thickness(8, 0, 0, 0),
            Padding = new Thickness(8, 2, 8, 2),
            CornerRadius = new CornerRadius(10),
            Background = new SolidColorBrush(Color.FromArgb(40, statusColor.R, statusColor.G, statusColor.B)),
            Child = new TextBlock
            {
                Text = state.Label,
                FontSize = 11,
                FontWeight = FontWeights.SemiBold,
                Foreground = new SolidColorBrush(statusColor)
            }
        };
        titleRow.Children.Add(statusPill);

        if (rule.IsEnabled && rule.AutoWatch && _store.Config.GlobalAutoWatch)
        {
            titleRow.Children.Add(new Border
            {
                Margin = new Thickness(6, 0, 0, 0),
                Padding = new Thickness(7, 2, 7, 2),
                CornerRadius = new CornerRadius(10),
                Background = new SolidColorBrush(Color.FromArgb(45, 99, 102, 241)),
                Child = new TextBlock
                {
                    Text = "Auto",
                    FontSize = 10.5,
                    FontWeight = FontWeights.SemiBold,
                    Foreground = new SolidColorBrush(Color.FromRgb(165, 180, 252))
                }
            });
        }
        infoStack.Children.Add(titleRow);

        var tzRow = new StackPanel { Orientation = Orientation.Horizontal };
        var phaseIcon = phase switch
        {
            DayPhase.Dawn => "🌅",
            DayPhase.Day => "☀️",
            DayPhase.Evening => "🌇",
            _ => "🌙"
        };
        var tzEntry = TimeZoneEntry.ForWindowsId(rule.WindowsTimeZoneId);
        var tzBtn = new Button
        {
            Style = (Style)FindResource("GlassButton"),
            Padding = new Thickness(10, 4, 10, 4),
            FontSize = 12,
            Content = $"{phaseIcon}  {tzEntry.DisplayLabel}  ·  {TimeZoneEntry.FormatUtcOffset(utcNow, rule.WindowsTimeZoneId)}  ▾"
        };
        tzBtn.Click += (_, _) =>
        {
            var picker = new TimeZonePickerWindow($"Time Zone for {rule.AppName}", rule.WindowsTimeZoneId, _store.Config.Use24HourClock)
            {
                Owner = this
            };
            if (picker.ShowDialog() == true && !string.IsNullOrWhiteSpace(picker.SelectedWindowsTimeZoneId))
            {
                _store.UpdateTimeZone(rule.Id, picker.SelectedWindowsTimeZoneId);
            }
        };
        tzRow.Children.Add(tzBtn);

        tzRow.Children.Add(new TextBlock
        {
            Text = TimeZoneEntry.FormatRelativeToSystem(utcNow, rule.WindowsTimeZoneId),
            FontSize = 11.5,
            Foreground = new SolidColorBrush(Color.FromRgb(166, 180, 204)),
            VerticalAlignment = VerticalAlignment.Center,
            Margin = new Thickness(10, 0, 0, 0)
        });
        infoStack.Children.Add(tzRow);

        Grid.SetColumn(infoStack, 1);
        grid.Children.Add(infoStack);

        // Live Analog + Digital Clock
        var clockRow = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(12, 0, 14, 0) };
        var analog = new AnalogClockControl
        {
            Width = 38,
            Height = 38,
            WindowsTimeZoneId = effectiveTz,
            UtcTime = utcNow,
            Opacity = rule.IsEnabled ? 1.0 : 0.45,
            Margin = new Thickness(0, 0, 12, 0)
        };
        var digitalStack = new StackPanel { VerticalAlignment = VerticalAlignment.Center, MinWidth = 110 };
        var digitalTime = new TextBlock
        {
            Text = TimeZoneEntry.FormatTime(utcNow, effectiveTz, _store.Config.Use24HourClock, includeSeconds: true),
            FontSize = 18,
            FontWeight = FontWeights.SemiBold,
            Foreground = rule.IsEnabled ? Brushes.White : new SolidColorBrush(Color.FromRgb(148, 163, 184)),
            HorizontalAlignment = HorizontalAlignment.Right
        };
        var dateLabel = new TextBlock
        {
            Text = $"{TimeZoneEntry.FormatDate(utcNow, effectiveTz)}  ·  {TimeZoneEntry.FormatUtcOffset(utcNow, effectiveTz)}",
            FontSize = 11,
            Foreground = new SolidColorBrush(Color.FromRgb(166, 180, 204)),
            HorizontalAlignment = HorizontalAlignment.Right
        };
        digitalStack.Children.Add(digitalTime);
        digitalStack.Children.Add(dateLabel);
        clockRow.Children.Add(analog);
        clockRow.Children.Add(digitalStack);
        Grid.SetColumn(clockRow, 2);
        grid.Children.Add(clockRow);

        // Right controls
        var actions = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        var toggle = new CheckBox
        {
            Style = (Style)FindResource("GlassToggleSwitch"),
            IsChecked = rule.IsEnabled,
            VerticalAlignment = VerticalAlignment.Center,
            Margin = new Thickness(0, 0, 10, 0)
        };
        toggle.Click += (_, _) => _store.SetEnabled(rule.Id, toggle.IsChecked == true);
        actions.Children.Add(toggle);

        var primaryBtn = new Button { MinWidth = 92, Margin = new Thickness(0, 0, 8, 0) };
        switch (state.Kind)
        {
            case RuleRuntimeKind.RunningShifted:
                primaryBtn.Style = (Style)FindResource("GlassButton");
                primaryBtn.Content = "↺ Reset";
                primaryBtn.Click += async (_, _) => await _store.RestoreToSystemTimeAsync(rule, disableRule: true);
                break;
            case RuleRuntimeKind.NeedsRestore:
                primaryBtn.Style = (Style)FindResource("GlassProminentButton");
                primaryBtn.Background = new SolidColorBrush(Color.FromRgb(234, 88, 12));
                primaryBtn.Content = "↺ Restore";
                primaryBtn.Click += async (_, _) => await _store.RestoreToSystemTimeAsync(rule, disableRule: true);
                break;
            default:
                primaryBtn.Style = (Style)FindResource("GlassProminentButton");
                primaryBtn.Content = state.IsRunning ? "↻ Relaunch" : "▶ Launch";
                primaryBtn.IsEnabled = rule.IsEnabled && state.Kind != RuleRuntimeKind.Transitioning;
                primaryBtn.Click += async (_, _) => await _store.LaunchOrRelaunchAsync(rule);
                break;
        }
        actions.Children.Add(primaryBtn);

        var moreBtn = new Button
        {
            Style = (Style)FindResource("GlassButton"),
            Content = "•••",
            Padding = new Thickness(9, 5, 9, 5)
        };
        var menu = new ContextMenu();
        var miRelaunch = new MenuItem { Header = state.IsRunning ? "Relaunch with Assigned TZ" : "Launch with Assigned TZ" };
        miRelaunch.Click += async (_, _) => await _store.LaunchOrRelaunchAsync(rule);
        menu.Items.Add(miRelaunch);

        var miReset = new MenuItem { Header = "Reset to Windows System Time" };
        miReset.Click += async (_, _) => await _store.RestoreToSystemTimeAsync(rule, disableRule: true);
        menu.Items.Add(miReset);
        menu.Items.Add(new Separator());

        var miAuto = new MenuItem { Header = "Auto-Watch This App", IsCheckable = true, IsChecked = rule.AutoWatch };
        miAuto.Click += (_, _) => _store.SetAutoWatch(rule.Id, miAuto.IsChecked);
        menu.Items.Add(miAuto);

        var miModeHook = new MenuItem
        {
            Header = "Mode: Win32 Hook DLL + TZ (Recommended)",
            IsCheckable = true,
            IsChecked = rule.LaunchMode == WindowsLaunchMode.HookAndEnv
        };
        miModeHook.Click += (_, _) => _store.SetLaunchMode(rule.Id, WindowsLaunchMode.HookAndEnv);
        menu.Items.Add(miModeHook);

        var miModeEnv = new MenuItem
        {
            Header = "Mode: TZ Environment Variable Only",
            IsCheckable = true,
            IsChecked = rule.LaunchMode == WindowsLaunchMode.EnvOnly
        };
        miModeEnv.Click += (_, _) => _store.SetLaunchMode(rule.Id, WindowsLaunchMode.EnvOnly);
        menu.Items.Add(miModeEnv);

        menu.Items.Add(new Separator());
        var miRemove = new MenuItem { Header = "Remove Rule", Foreground = new SolidColorBrush(Color.FromRgb(248, 113, 113)) };
        miRemove.Click += (_, _) => _store.RemoveRule(rule);
        menu.Items.Add(miRemove);

        moreBtn.ContextMenu = menu;
        moreBtn.Click += (_, _) =>
        {
            menu.PlacementTarget = moreBtn;
            menu.IsOpen = true;
        };
        actions.Children.Add(moreBtn);

        Grid.SetColumn(actions, 3);
        grid.Children.Add(actions);

        card.Child = grid;
        card.Tag = new RuleCardClockRefs(rule, analog, digitalTime, dateLabel);
        return card;
    }

    private void AutoWatchBtn_Click(object sender, RoutedEventArgs e)
    {
        _store.Config.GlobalAutoWatch = !_store.Config.GlobalAutoWatch;
        _store.SaveAndNotify(notifyWidget: true);
    }

    private void WidgetBtn_Click(object sender, RoutedEventArgs e)
    {
        _store.Config.ShowDesktopWidget = !_store.Config.ShowDesktopWidget;
        _store.SaveAndNotify(notifyWidget: true);
    }

    private void ResetMenuBtn_Click(object sender, RoutedEventArgs e)
    {
        if (ResetMenuBtn.ContextMenu != null)
        {
            ResetMenuBtn.ContextMenu.PlacementTarget = ResetMenuBtn;
            ResetMenuBtn.ContextMenu.IsOpen = true;
        }
    }

    private async void PauseAll_Click(object sender, RoutedEventArgs e)
    {
        await _store.PauseAndRestoreAllRunningAsync();
    }

    private async void ZeroOutAll_Click(object sender, RoutedEventArgs e)
    {
        var result = MessageBox.Show(
            "This disables Auto-Watch, restores any shifted running apps back to Windows system time, and deletes all saved app rules. Continue?",
            "Zero Out & Reset Everything?",
            MessageBoxButton.YesNo,
            MessageBoxImage.Warning);
        if (result == MessageBoxResult.Yes)
        {
            await _store.ResetEverythingToFactoryAsync();
        }
    }

    private void SettingsBtn_Click(object sender, RoutedEventArgs e)
    {
        var win = new SettingsWindow(_store) { Owner = this };
        win.ShowDialog();
    }

    private void AddAppBtn_Click(object sender, RoutedEventArgs e)
    {
        var picker = new AppPickerWindow(_store) { Owner = this };
        picker.ShowDialog();
    }

    private void SearchBox_TextChanged(object sender, TextChangedEventArgs e)
    {
        _searchFilter = SearchBox.Text;
        SearchPlaceholder.Visibility = string.IsNullOrEmpty(_searchFilter) ? Visibility.Visible : Visibility.Collapsed;
        RebuildUI();
    }

    private void DismissBanner_Click(object sender, RoutedEventArgs e)
    {
        _store.DismissBanner();
    }

    private sealed record RuleCardClockRefs(AppRule Rule, AnalogClockControl AnalogClock, TextBlock DigitalTime, TextBlock DateLabel);
}
