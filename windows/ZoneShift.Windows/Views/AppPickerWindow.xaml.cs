using System;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using Microsoft.Win32;
using ZoneShift.Windows.Models;
using ZoneShift.Windows.Services;

namespace ZoneShift.Windows.Views;

public partial class AppPickerWindow : Window
{
    private readonly ZoneShiftStore _store;
    private InstalledApp? _selectedApp;
    private string _selectedTzId = "Eastern Standard Time";

    public AppPickerWindow(ZoneShiftStore store)
    {
        InitializeComponent();
        _store = store;

        SourceInitialized += (_, _) => DwmGlassHelper.ApplyDarkMica(this);
        UpdateTzButton();
        PopulateQuickChips();
        PopulateApps(string.Empty);
    }

    private void UpdateTzButton()
    {
        var entry = TimeZoneEntry.ForWindowsId(_selectedTzId);
        ChooseTzBtn.Content = $"🌐  {entry.DisplayLabel} ({TimeZoneEntry.FormatUtcOffset(DateTime.UtcNow, _selectedTzId)})  ▾";
    }

    private void PopulateQuickChips()
    {
        QuickChipsPanel.Children.Clear();
        var chips = new (string id, string label)[]
        {
            ("Eastern Standard Time", "US East"),
            ("Pacific Standard Time", "US West"),
            ("GMT Standard Time", "London"),
            ("W. Europe Standard Time", "Europe"),
            ("Arabian Standard Time", "Dubai"),
            ("Iran Standard Time", "Tehran"),
            ("Tokyo Standard Time", "Tokyo"),
            ("UTC", "UTC")
        };

        foreach (var (id, label) in chips)
        {
            bool active = string.Equals(_selectedTzId, id, StringComparison.OrdinalIgnoreCase);
            var chip = new Button
            {
                Style = (Style)FindResource("GlassButton"),
                Content = label,
                FontSize = 11.5,
                Padding = new Thickness(9, 4, 9, 4),
                Margin = new Thickness(0, 0, 6, 4),
                Background = new SolidColorBrush(active ? Color.FromArgb(90, 10, 132, 255) : Color.FromArgb(28, 255, 255, 255))
            };
            var captured = id;
            chip.Click += (_, _) =>
            {
                _selectedTzId = captured;
                UpdateTzButton();
                PopulateQuickChips();
            };
            QuickChipsPanel.Children.Add(chip);
        }
    }

    private void PopulateApps(string query)
    {
        AppsPanel.Children.Clear();
        var apps = _store.InstalledApps
            .Where(a => string.IsNullOrEmpty(query)
                || a.Name.Contains(query, StringComparison.OrdinalIgnoreCase)
                || a.ExecutablePath.Contains(query, StringComparison.OrdinalIgnoreCase))
            .ToList();

        foreach (var app in apps)
        {
            bool selected = _selectedApp != null &&
                string.Equals(_selectedApp.ExecutablePath, app.ExecutablePath, StringComparison.OrdinalIgnoreCase);

            var row = new Grid();
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            var icon = _store.GetIcon(app.ExecutablePath);
            if (icon != null)
            {
                var img = new Image { Source = icon, Width = 28, Height = 28, Margin = new Thickness(0, 0, 10, 0) };
                Grid.SetColumn(img, 0);
                row.Children.Add(img);
            }

            var textStack = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
            textStack.Children.Add(new TextBlock { Text = app.Name, FontSize = 13, FontWeight = selected ? FontWeights.Bold : FontWeights.SemiBold, Foreground = Brushes.White });
            textStack.Children.Add(new TextBlock { Text = app.ExecutablePath, FontSize = 10.5, Foreground = new SolidColorBrush(Color.FromRgb(148, 163, 184)), TextTrimming = TextTrimming.CharacterEllipsis });
            Grid.SetColumn(textStack, 1);
            row.Children.Add(textStack);

            if (selected)
            {
                var check = new TextBlock { Text = "✓", FontSize = 16, FontWeight = FontWeights.Bold, Foreground = new SolidColorBrush(Color.FromRgb(56, 189, 248)), VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(8, 0, 0, 0) };
                Grid.SetColumn(check, 2);
                row.Children.Add(check);
            }

            var btn = new Button
            {
                Style = (Style)FindResource("GlassButton"),
                HorizontalContentAlignment = HorizontalAlignment.Stretch,
                Margin = new Thickness(0, 0, 0, 6),
                Padding = new Thickness(12, 8, 12, 8),
                Background = new SolidColorBrush(selected ? Color.FromArgb(65, 10, 132, 255) : Color.FromArgb(26, 255, 255, 255)),
                Content = row
            };
            var captured = app;
            btn.Click += (_, _) =>
            {
                _selectedApp = captured;
                AddConfirmBtn.IsEnabled = true;
                PopulateApps(SearchBox.Text.Trim());
            };
            AppsPanel.Children.Add(btn);
        }
    }

    private void SearchBox_TextChanged(object sender, TextChangedEventArgs e)
    {
        SearchHint.Visibility = string.IsNullOrEmpty(SearchBox.Text) ? Visibility.Visible : Visibility.Collapsed;
        PopulateApps(SearchBox.Text.Trim());
    }

    private void ChooseTzBtn_Click(object sender, RoutedEventArgs e)
    {
        var picker = new TimeZonePickerWindow("Select Time Zone", _selectedTzId, _store.Config.Use24HourClock)
        {
            Owner = this
        };
        if (picker.ShowDialog() == true && !string.IsNullOrWhiteSpace(picker.SelectedWindowsTimeZoneId))
        {
            _selectedTzId = picker.SelectedWindowsTimeZoneId;
            UpdateTzButton();
            PopulateQuickChips();
        }
    }

    private void BrowseExe_Click(object sender, RoutedEventArgs e)
    {
        var dlg = new OpenFileDialog
        {
            Title = "Choose a Windows Application (.exe)",
            Filter = "Applications (*.exe)|*.exe",
            CheckFileExists = true
        };
        if (dlg.ShowDialog(this) == true && File.Exists(dlg.FileName))
        {
            var app = new InstalledApp
            {
                Name = Path.GetFileNameWithoutExtension(dlg.FileName),
                ExecutablePath = dlg.FileName,
                Source = "Custom"
            };
            if (!_store.InstalledApps.Any(a => string.Equals(a.ExecutablePath, app.ExecutablePath, StringComparison.OrdinalIgnoreCase)))
            {
                _store.InstalledApps.Insert(0, app);
            }
            _selectedApp = app;
            AddConfirmBtn.IsEnabled = true;
            PopulateApps(SearchBox.Text.Trim());
        }
    }

    private void AddConfirmBtn_Click(object sender, RoutedEventArgs e)
    {
        if (_selectedApp == null) return;
        _store.AddRule(_selectedApp, _selectedTzId);
        Close();
    }
}
