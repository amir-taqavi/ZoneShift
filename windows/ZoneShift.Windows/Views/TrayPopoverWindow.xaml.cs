using System;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Threading;
using ZoneShift.Windows.Models;
using ZoneShift.Windows.Services;

namespace ZoneShift.Windows.Views;

public partial class TrayPopoverWindow : Window
{
    private readonly ZoneShiftStore _store;
    private readonly Action _openMain;
    private readonly Action _quitApp;
    private readonly DispatcherTimer _timer;

    public TrayPopoverWindow(ZoneShiftStore store, Action openMain, Action quitApp)
    {
        InitializeComponent();
        _store = store;
        _openMain = openMain;
        _quitApp = quitApp;

        _timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        _timer.Tick += (_, _) => { if (IsVisible) Rebuild(); };
        _timer.Start();

        _store.StateChanged += () => Dispatcher.Invoke(() => { if (IsVisible) Rebuild(); });
    }

    public void PositionNearTrayAndShow()
    {
        Rebuild();
        Show();
        UpdateLayout();
        var work = SystemParameters.WorkArea;
        Left = work.Right - ActualWidth - 6;
        Top = work.Bottom - ActualHeight - 6;
        Activate();
    }

    private void Rebuild()
    {
        var utc = DateTime.UtcNow;
        var sysTz = TimeZoneInfo.Local.Id;
        TrayAnalogClock.WindowsTimeZoneId = sysTz;
        TrayAnalogClock.UtcTime = utc;
        TrayPcLabel.Text = $"PC · {TimeZoneEntry.ForWindowsId(sysTz).ShortCity}";
        TrayPcTime.Text = TimeZoneEntry.FormatTime(utc, sysTz, _store.Config.Use24HourClock, includeSeconds: true);

        TileAutoBtn.Content = _store.Config.GlobalAutoWatch ? "● Auto-Watch: ON" : "○ Auto-Watch: OFF";
        TileAutoBtn.Background = new SolidColorBrush(_store.Config.GlobalAutoWatch
            ? Color.FromArgb(75, 99, 102, 241)
            : Color.FromArgb(35, 255, 255, 255));

        TileWidgetBtn.Content = _store.Config.ShowDesktopWidget ? "● Widget: Visible" : "○ Widget: Hidden";
        TileWidgetBtn.Background = new SolidColorBrush(_store.Config.ShowDesktopWidget
            ? Color.FromArgb(75, 10, 132, 255)
            : Color.FromArgb(35, 255, 255, 255));

        TrayResetAllBtn.Visibility = (_store.ActiveShiftedCount > 0 || _store.HasAnyEnabledRule)
            ? Visibility.Visible
            : Visibility.Collapsed;
        TrayZeroOutBtn.Visibility = _store.Config.Rules.Count > 0 ? Visibility.Visible : Visibility.Collapsed;

        TrayRulesPanel.Children.Clear();
        if (_store.Config.Rules.Count == 0)
        {
            TrayRulesPanel.Children.Add(new TextBlock
            {
                Text = "No apps configured yet.",
                FontSize = 12,
                Foreground = new SolidColorBrush(Color.FromRgb(166, 180, 204)),
                HorizontalAlignment = HorizontalAlignment.Center,
                Margin = new Thickness(0, 14, 0, 14)
            });
            return;
        }

        foreach (var rule in _store.Config.Rules)
        {
            var state = _store.GetState(rule);
            var effTz = rule.IsEnabled ? rule.WindowsTimeZoneId : sysTz;

            var rowBorder = new Border
            {
                Margin = new Thickness(0, 0, 0, 6),
                Padding = new Thickness(10, 7, 10, 7),
                CornerRadius = new CornerRadius(14),
                Background = new SolidColorBrush(Color.FromArgb(26, 255, 255, 255))
            };

            var grid = new Grid();
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            var icon = _store.GetIcon(rule.ExecutablePath);
            if (icon != null)
            {
                var img = new Image { Source = icon, Width = 26, Height = 26, Margin = new Thickness(0, 0, 8, 0) };
                Grid.SetColumn(img, 0);
                grid.Children.Add(img);
            }

            var left = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
            left.Children.Add(new TextBlock { Text = rule.AppName, FontSize = 12.5, FontWeight = FontWeights.SemiBold, Foreground = Brushes.White });
            left.Children.Add(new TextBlock { Text = TimeZoneEntry.ForWindowsId(rule.WindowsTimeZoneId).ShortCity, FontSize = 10.5, Foreground = new SolidColorBrush(Color.FromRgb(166, 180, 204)) });
            Grid.SetColumn(left, 1);
            grid.Children.Add(left);

            var time = new TextBlock
            {
                Text = TimeZoneEntry.FormatTime(utc, effTz, _store.Config.Use24HourClock, includeSeconds: false),
                FontSize = 13.5,
                FontWeight = FontWeights.Bold,
                Foreground = Brushes.White,
                VerticalAlignment = VerticalAlignment.Center,
                Margin = new Thickness(8, 0, 8, 0)
            };
            Grid.SetColumn(time, 2);
            grid.Children.Add(time);

            var btn = new Button
            {
                Style = (Style)FindResource(state.Kind == RuleRuntimeKind.RunningShifted ? "GlassButton" : "GlassProminentButton"),
                Content = state.Kind == RuleRuntimeKind.RunningShifted ? "↺" : (state.IsRunning ? "↻" : "▶"),
                Padding = new Thickness(8, 3, 8, 3),
                FontSize = 11
            };
            var captured = rule;
            btn.Click += async (_, _) =>
            {
                if (state.Kind == RuleRuntimeKind.RunningShifted)
                    await _store.RestoreToSystemTimeAsync(captured, disableRule: true);
                else
                    await _store.LaunchOrRelaunchAsync(captured);
            };
            Grid.SetColumn(btn, 3);
            grid.Children.Add(btn);

            rowBorder.Child = grid;
            TrayRulesPanel.Children.Add(rowBorder);
        }
    }

    private void Window_Deactivated(object sender, EventArgs e) => Hide();

    private void TileAuto_Click(object sender, RoutedEventArgs e)
    {
        _store.Config.GlobalAutoWatch = !_store.Config.GlobalAutoWatch;
        _store.SaveAndNotify(notifyWidget: true);
    }

    private void TileWidget_Click(object sender, RoutedEventArgs e)
    {
        _store.Config.ShowDesktopWidget = !_store.Config.ShowDesktopWidget;
        _store.SaveAndNotify(notifyWidget: true);
    }

    private async void TrayResetAll_Click(object sender, RoutedEventArgs e)
    {
        await _store.PauseAndRestoreAllRunningAsync();
    }

    private async void TrayZeroOut_Click(object sender, RoutedEventArgs e)
    {
        Hide();
        var res = MessageBox.Show("Restore all shifted apps to Windows system time and remove all rules?", "Zero Out Everything?", MessageBoxButton.YesNo, MessageBoxImage.Warning);
        if (res == MessageBoxResult.Yes)
        {
            await _store.ResetEverythingToFactoryAsync();
        }
    }

    private void OpenApp_Click(object sender, RoutedEventArgs e)
    {
        Hide();
        _openMain();
    }

    private void Quit_Click(object sender, RoutedEventArgs e) => _quitApp();
}
