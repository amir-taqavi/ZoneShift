using System;
using System.Diagnostics;
using System.IO;
using System.Windows;
using ZoneShift.Windows.Models;
using ZoneShift.Windows.Services;

namespace ZoneShift.Windows.Views;

public partial class SettingsWindow : Window
{
    private readonly ZoneShiftStore _store;

    public SettingsWindow(ZoneShiftStore store)
    {
        InitializeComponent();
        _store = store;

        SourceInitialized += (_, _) => DwmGlassHelper.ApplyDarkMica(this);
        SyncControls();
    }

    private void SyncControls()
    {
        AutoWatchToggle.IsChecked = _store.Config.GlobalAutoWatch;
        Clock24Toggle.IsChecked = _store.Config.Use24HourClock;
        StartupToggle.IsChecked = StartupService.IsEnabled();
        WidgetToggle.IsChecked = _store.Config.ShowDesktopWidget;

        bool dllPresent = File.Exists(ProcessInjector.HookDllPath);
        HookStatusText.Text = dllPresent
            ? "ZoneShiftHook.dll detected beside ZoneShift.exe ✓"
            : "ZoneShiftHook.dll not found — only TZ env mode available";
    }

    private void AutoWatchToggle_Click(object sender, RoutedEventArgs e)
    {
        _store.Config.GlobalAutoWatch = AutoWatchToggle.IsChecked == true;
        _store.SaveAndNotify(notifyWidget: true);
    }

    private void Clock24Toggle_Click(object sender, RoutedEventArgs e)
    {
        _store.Config.Use24HourClock = Clock24Toggle.IsChecked == true;
        _store.SaveAndNotify(notifyWidget: true);
    }

    private void StartupToggle_Click(object sender, RoutedEventArgs e)
    {
        StartupService.SetEnabled(StartupToggle.IsChecked == true);
        StartupToggle.IsChecked = StartupService.IsEnabled();
    }

    private void WidgetToggle_Click(object sender, RoutedEventArgs e)
    {
        _store.Config.ShowDesktopWidget = WidgetToggle.IsChecked == true;
        _store.SaveAndNotify(notifyWidget: true);
    }

    private void PinDesktop_Click(object sender, RoutedEventArgs e)
    {
        _store.Config.WidgetPinMode = WidgetPinMode.Desktop;
        _store.SaveAndNotify(notifyWidget: true);
    }

    private void PinFloat_Click(object sender, RoutedEventArgs e)
    {
        _store.Config.WidgetPinMode = WidgetPinMode.Floating;
        _store.SaveAndNotify(notifyWidget: true);
    }

    private void SizeCompact_Click(object sender, RoutedEventArgs e)
    {
        _store.Config.WidgetSizeMode = WidgetSizeMode.Compact;
        _store.SaveAndNotify(notifyWidget: true);
    }

    private void SizeExpanded_Click(object sender, RoutedEventArgs e)
    {
        _store.Config.WidgetSizeMode = WidgetSizeMode.Expanded;
        _store.SaveAndNotify(notifyWidget: true);
    }

    private async void RunTest_Click(object sender, RoutedEventArgs e)
    {
        RunTestBtn.IsEnabled = false;
        var (sysOut, shiftedOut) = await _store.RunSelfTestAsync("Eastern Standard Time");
        TestResultText.Text = $"Windows System:  {sysOut}\nShifted Process: {shiftedOut}";
        TestResultText.Visibility = Visibility.Visible;
        RunTestBtn.IsEnabled = true;
    }

    private async void PauseAll_Click(object sender, RoutedEventArgs e)
    {
        await _store.PauseAndRestoreAllRunningAsync();
        SyncControls();
    }

    private async void ZeroOut_Click(object sender, RoutedEventArgs e)
    {
        var res = MessageBox.Show("Restore all shifted apps to Windows system time and remove all rules?", "Zero Out Everything?", MessageBoxButton.YesNo, MessageBoxImage.Warning);
        if (res == MessageBoxResult.Yes)
        {
            await _store.ResetEverythingToFactoryAsync();
            SyncControls();
        }
    }

    private void OpenConfig_Click(object sender, RoutedEventArgs e)
    {
        Process.Start(new ProcessStartInfo("explorer.exe", ConfigStore.ConfigDirectory) { UseShellExecute = true });
    }

    private void Done_Click(object sender, RoutedEventArgs e) => Close();
}
