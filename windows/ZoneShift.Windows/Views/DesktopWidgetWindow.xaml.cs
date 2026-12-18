using System;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;
using ZoneShift.Windows.Models;
using ZoneShift.Windows.Services;

namespace ZoneShift.Windows.Views;

public partial class DesktopWidgetWindow : Window
{
    private readonly ZoneShiftStore _store;
    private readonly Action _openMainWindow;
    private readonly DispatcherTimer _timer;

    public DesktopWidgetWindow(ZoneShiftStore store, Action openMainWindow)
    {
        InitializeComponent();
        _store = store;
        _openMainWindow = openMainWindow;

        if (_store.Config.WidgetLeft.HasValue && _store.Config.WidgetTop.HasValue)
        {
            Left = _store.Config.WidgetLeft.Value;
            Top = _store.Config.WidgetTop.Value;
        }
        else
        {
            var work = SystemParameters.WorkArea;
            Left = work.Right - 350;
            Top = work.Top + 24;
        }

        LocationChanged += (_, _) =>
        {
            if (IsLoaded)
            {
                _store.Config.WidgetLeft = Left;
                _store.Config.WidgetTop = Top;
                ConfigStore.Save(_store.Config);
            }
        };

        _store.StateChanged += () => Dispatcher.Invoke(RebuildContent);

        _timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        _timer.Tick += (_, _) => RebuildContent();
        _timer.Start();

        ApplyPinAndSize();
        RebuildContent();
    }

    public void ApplyPinAndSize()
    {
        bool compact = _store.Config.WidgetSizeMode == WidgetSizeMode.Compact;
        Width = compact ? 270 : 330;
        ExpandedFooter.Visibility = compact ? Visibility.Collapsed : Visibility.Visible;
        SizeBtn.Content = compact ? "⤢" : "⤡";

        bool floating = _store.Config.WidgetPinMode == WidgetPinMode.Floating;
        Topmost = floating;
        PinBtn.Content = floating ? "📌" : "🖥";
        if (!floating)
        {
            DwmGlassHelper.SendToDesktopLayer(this);
        }
    }

    private void RebuildContent()
    {
        var utc = DateTime.UtcNow;
        var sysTz = TimeZoneInfo.Local.Id;
        bool compact = _store.Config.WidgetSizeMode == WidgetSizeMode.Compact;

        WidgetSysClock.WindowsTimeZoneId = sysTz;
        WidgetSysClock.UtcTime = utc;
        WidgetSysClock.ShowSecondsHand = !compact;
        WidgetSysTimeText.Text = $"PC · {TimeZoneEntry.FormatTime(utc, sysTz, _store.Config.Use24HourClock, includeSeconds: !compact)}";

        FooterAutoBtn.Content = _store.Config.GlobalAutoWatch ? "● Auto" : "○ Auto";
        FooterResetBtn.Visibility = (_store.ActiveShiftedCount > 0 || _store.HasAnyEnabledRule)
            ? Visibility.Visible
            : Visibility.Collapsed;

        WidgetRulesPanel.Children.Clear();
        if (_store.Config.Rules.Count == 0)
        {
            WidgetRulesPanel.Children.Add(new TextBlock
            {
                Text = "No apps configured yet.\nClick Open to add apps.",
                FontSize = 11.5,
                Foreground = new SolidColorBrush(Color.FromRgb(166, 180, 204)),
                TextAlignment = TextAlignment.Center,
                Margin = new Thickness(8, 12, 8, 12)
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
                Padding = new Thickness(9, 6, 9, 6),
                CornerRadius = new CornerRadius(13),
                Background = new SolidColorBrush(Color.FromArgb(24, 255, 255, 255)),
                BorderBrush = new SolidColorBrush(Color.FromArgb(30, 255, 255, 255)),
                BorderThickness = new Thickness(0.8)
            };

            var grid = new Grid();
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            var icon = _store.GetIcon(rule.ExecutablePath);
            if (icon != null)
            {
                var img = new Image { Source = icon, Width = compact ? 22 : 26, Height = compact ? 22 : 26, Margin = new Thickness(0, 0, 8, 0), Opacity = rule.IsEnabled ? 1 : 0.45 };
                Grid.SetColumn(img, 0);
                grid.Children.Add(img);
            }

            var left = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
            left.Children.Add(new TextBlock { Text = rule.AppName, FontSize = 12, FontWeight = FontWeights.SemiBold, Foreground = Brushes.White, TextTrimming = TextTrimming.CharacterEllipsis });
            if (!compact)
            {
                left.Children.Add(new TextBlock
                {
                    Text = $"{TimeZoneEntry.ForWindowsId(rule.WindowsTimeZoneId).ShortCity} · {TimeZoneEntry.FormatUtcOffset(utc, rule.WindowsTimeZoneId)}",
                    FontSize = 10,
                    Foreground = new SolidColorBrush(Color.FromRgb(166, 180, 204))
                });
            }
            Grid.SetColumn(left, 1);
            grid.Children.Add(left);

            var timeText = new TextBlock
            {
                Text = TimeZoneEntry.FormatTime(utc, effTz, _store.Config.Use24HourClock, includeSeconds: !compact),
                FontSize = compact ? 12 : 13,
                FontWeight = FontWeights.Bold,
                Foreground = rule.IsEnabled ? Brushes.White : new SolidColorBrush(Color.FromRgb(148, 163, 184)),
                VerticalAlignment = VerticalAlignment.Center,
                Margin = new Thickness(6, 0, 8, 0)
            };
            Grid.SetColumn(timeText, 2);
            grid.Children.Add(timeText);

            var actionBtn = new Button
            {
                Style = (Style)FindResource(state.Kind == RuleRuntimeKind.RunningShifted ? "GlassButton" : "GlassProminentButton"),
                Content = state.Kind == RuleRuntimeKind.RunningShifted ? "↺" : (state.IsRunning ? "↻" : "▶"),
                Padding = new Thickness(7, 3, 7, 3),
                FontSize = 10.5,
                IsEnabled = rule.IsEnabled || state.Kind == RuleRuntimeKind.RunningShifted
            };
            var captured = rule;
            actionBtn.Click += async (_, _) =>
            {
                if (state.Kind == RuleRuntimeKind.RunningShifted)
                    await _store.RestoreToSystemTimeAsync(captured, disableRule: true);
                else
                    await _store.LaunchOrRelaunchAsync(captured);
            };
            Grid.SetColumn(actionBtn, 3);
            grid.Children.Add(actionBtn);

            rowBorder.Child = grid;
            WidgetRulesPanel.Children.Add(rowBorder);
        }
    }

    private void Card_MouseLeftButtonDown(object sender, MouseButtonEventArgs e)
    {
        if (e.ButtonState == MouseButtonState.Pressed)
        {
            DragMove();
        }
    }

    private void PinBtn_Click(object sender, RoutedEventArgs e)
    {
        _store.Config.WidgetPinMode = _store.Config.WidgetPinMode == WidgetPinMode.Desktop
            ? WidgetPinMode.Floating
            : WidgetPinMode.Desktop;
        _store.SaveAndNotify(notifyWidget: true);
    }

    private void SizeBtn_Click(object sender, RoutedEventArgs e)
    {
        _store.Config.WidgetSizeMode = _store.Config.WidgetSizeMode == WidgetSizeMode.Compact
            ? WidgetSizeMode.Expanded
            : WidgetSizeMode.Compact;
        _store.SaveAndNotify(notifyWidget: true);
    }

    private void HideWidget_Click(object sender, RoutedEventArgs e)
    {
        _store.Config.ShowDesktopWidget = false;
        _store.SaveAndNotify(notifyWidget: true);
    }

    private void FooterAutoBtn_Click(object sender, RoutedEventArgs e)
    {
        _store.Config.GlobalAutoWatch = !_store.Config.GlobalAutoWatch;
        _store.SaveAndNotify(notifyWidget: true);
    }

    private async void FooterResetBtn_Click(object sender, RoutedEventArgs e)
    {
        await _store.PauseAndRestoreAllRunningAsync();
    }

    private void OpenMain_Click(object sender, RoutedEventArgs e)
    {
        _openMainWindow();
    }
}
