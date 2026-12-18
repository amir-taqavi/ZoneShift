using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows;
using Forms = System.Windows.Forms;
using ZoneShift.Windows.Services;
using ZoneShift.Windows.Views;

namespace ZoneShift.Windows;

public partial class App : System.Windows.Application
{
    public ZoneShiftStore Store { get; private set; } = null!;
    private MainWindow? _mainWindow;
    private DesktopWidgetWindow? _widgetWindow;
    private TrayPopoverWindow? _trayPopover;
    private Forms.NotifyIcon? _trayIcon;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);

        Store = new ZoneShiftStore();
        Store.WidgetConfigChanged += SyncWidgetWindow;

        SetupSystemTray();
        ShowMainWindow();
        SyncWidgetWindow();
    }

    public void ShowMainWindow()
    {
        if (_mainWindow == null)
        {
            _mainWindow = new MainWindow(Store, ShowMainWindow, SyncWidgetWindow);
            _mainWindow.Closing += (_, args) =>
            {
                // Keep running in System Tray / Desktop Widget when main window closes
                args.Cancel = true;
                _mainWindow.Hide();
            };
        }

        if (!_mainWindow.IsVisible)
        {
            _mainWindow.Show();
        }
        if (_mainWindow.WindowState == WindowState.Minimized)
        {
            _mainWindow.WindowState = WindowState.Normal;
        }
        _mainWindow.Activate();
    }

    public void SyncWidgetWindow()
    {
        if (Store.Config.ShowDesktopWidget)
        {
            if (_widgetWindow == null)
            {
                _widgetWindow = new DesktopWidgetWindow(Store, ShowMainWindow);
            }
            _widgetWindow.ApplyPinAndSize();
            if (!_widgetWindow.IsVisible)
            {
                _widgetWindow.Show();
            }
        }
        else
        {
            _widgetWindow?.Hide();
        }
    }

    private void SetupSystemTray()
    {
        _trayIcon = new Forms.NotifyIcon
        {
            Icon = CreateTrayClockIcon(),
            Text = "ZoneShift — Per-App Time Zones",
            Visible = true
        };

        var menu = new Forms.ContextMenuStrip();
        menu.Items.Add("Open ZoneShift", null, (_, _) => Dispatcher.Invoke(ShowMainWindow));
        menu.Items.Add("Toggle Desktop Widget", null, (_, _) => Dispatcher.Invoke(() =>
        {
            Store.Config.ShowDesktopWidget = !Store.Config.ShowDesktopWidget;
            Store.SaveAndNotify(notifyWidget: true);
        }));
        menu.Items.Add(new Forms.ToolStripSeparator());
        menu.Items.Add("Pause All && Restore PC Time", null, (_, _) => Dispatcher.Invoke(async () =>
        {
            await Store.PauseAndRestoreAllRunningAsync();
        }));
        menu.Items.Add(new Forms.ToolStripSeparator());
        menu.Items.Add("Quit ZoneShift", null, (_, _) => Dispatcher.Invoke(QuitApplication));

        _trayIcon.ContextMenuStrip = menu;
        _trayIcon.MouseClick += (_, args) =>
        {
            if (args.Button == Forms.MouseButtons.Left)
            {
                Dispatcher.Invoke(ToggleTrayPopover);
            }
        };
        _trayIcon.DoubleClick += (_, _) => Dispatcher.Invoke(ShowMainWindow);
    }

    private void ToggleTrayPopover()
    {
        if (_trayPopover == null)
        {
            _trayPopover = new TrayPopoverWindow(Store, ShowMainWindow, QuitApplication);
        }

        if (_trayPopover.IsVisible)
        {
            _trayPopover.Hide();
        }
        else
        {
            _trayPopover.PositionNearTrayAndShow();
        }
    }

    public void QuitApplication()
    {
        if (_trayIcon != null)
        {
            _trayIcon.Visible = false;
            _trayIcon.Dispose();
            _trayIcon = null;
        }
        Shutdown();
    }

    private static Icon CreateTrayClockIcon()
    {
        using var bmp = new Bitmap(32, 32);
        using var g = Graphics.FromImage(bmp);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.Clear(Color.Transparent);

        using var bg = new LinearGradientBrush(new Rectangle(2, 2, 28, 28), Color.FromArgb(30, 64, 175), Color.FromArgb(6, 182, 212), 45f);
        g.FillEllipse(bg, 2, 2, 28, 28);

        using var rim = new Pen(Color.FromArgb(200, 255, 255, 255), 1.6f);
        g.DrawEllipse(rim, 3, 3, 26, 26);

        using var hand = new Pen(Color.White, 2.2f) { StartCap = LineCap.Round, EndCap = LineCap.Round };
        g.DrawLine(hand, 16, 16, 16, 8);
        g.DrawLine(hand, 16, 16, 22, 19);

        using var sec = new Pen(Color.FromArgb(255, 180, 50), 1.6f) { StartCap = LineCap.Round, EndCap = LineCap.Round };
        g.DrawLine(sec, 16, 16, 10, 21);

        var hIcon = bmp.GetHicon();
        return Icon.FromHandle(hIcon);
    }
}
