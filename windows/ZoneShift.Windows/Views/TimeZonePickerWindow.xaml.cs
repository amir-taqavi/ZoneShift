using System;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using ZoneShift.Windows.Models;
using ZoneShift.Windows.Services;

namespace ZoneShift.Windows.Views;

public partial class TimeZonePickerWindow : Window
{
    private readonly string _currentId;
    private readonly bool _use24Hour;
    public string? SelectedWindowsTimeZoneId { get; private set; }

    public TimeZonePickerWindow(string title, string currentWindowsTzId, bool use24Hour)
    {
        InitializeComponent();
        _currentId = currentWindowsTzId;
        _use24Hour = use24Hour;
        Title = title;
        TitleHeading.Text = title;
        var utc = DateTime.UtcNow;
        SystemSubtitle.Text = $"Windows PC: {TimeZoneInfo.Local.Id} ({TimeZoneEntry.FormatUtcOffset(utc, TimeZoneInfo.Local.Id)})";

        SourceInitialized += (_, _) => DwmGlassHelper.ApplyDarkMica(this);
        PopulateList(string.Empty);
    }

    private void SearchBox_TextChanged(object sender, TextChangedEventArgs e)
    {
        SearchHint.Visibility = string.IsNullOrEmpty(SearchBox.Text) ? Visibility.Visible : Visibility.Collapsed;
        PopulateList(SearchBox.Text.Trim());
    }

    private void PopulateList(string query)
    {
        ListPanel.Children.Clear();
        var utc = DateTime.UtcNow;

        bool Matches(TimeZoneEntry entry) =>
            string.IsNullOrEmpty(query)
            || entry.DisplayLabel.Contains(query, StringComparison.OrdinalIgnoreCase)
            || entry.WindowsId.Contains(query, StringComparison.OrdinalIgnoreCase)
            || entry.IanaId.Contains(query, StringComparison.OrdinalIgnoreCase)
            || entry.ShortCity.Contains(query, StringComparison.OrdinalIgnoreCase);

        var presets = TimeZoneEntry.Presets.Where(Matches).ToList();
        if (presets.Count > 0)
        {
            ListPanel.Children.Add(MakeSectionHeader("POPULAR REGIONS"));
            foreach (var p in presets) ListPanel.Children.Add(MakeRow(p, utc));
        }

        var all = TimeZoneEntry.AllEntries.Where(Matches).ToList();
        ListPanel.Children.Add(MakeSectionHeader($"ALL TIME ZONES ({all.Count})"));
        foreach (var entry in all) ListPanel.Children.Add(MakeRow(entry, utc));
    }

    private static TextBlock MakeSectionHeader(string text) => new()
    {
        Text = text,
        FontSize = 10.5,
        FontWeight = FontWeights.Bold,
        Foreground = new SolidColorBrush(Color.FromRgb(148, 163, 184)),
        Margin = new Thickness(4, 10, 4, 6)
    };

    private Button MakeRow(TimeZoneEntry entry, DateTime utc)
    {
        bool selected = string.Equals(entry.WindowsId, _currentId, StringComparison.OrdinalIgnoreCase);
        var grid = new Grid { HorizontalAlignment = HorizontalAlignment.Stretch };
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        var left = new StackPanel();
        left.Children.Add(new TextBlock
        {
            Text = selected ? $"✓  {entry.DisplayLabel}" : entry.DisplayLabel,
            FontSize = 13,
            FontWeight = selected ? FontWeights.Bold : FontWeights.SemiBold,
            Foreground = Brushes.White
        });
        left.Children.Add(new TextBlock
        {
            Text = $"{entry.IanaId}  ·  {TimeZoneEntry.FormatUtcOffset(utc, entry.WindowsId)}  ·  {TimeZoneEntry.FormatRelativeToSystem(utc, entry.WindowsId)}",
            FontSize = 11,
            Foreground = new SolidColorBrush(Color.FromRgb(166, 180, 204))
        });

        var right = new StackPanel { HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Center };
        right.Children.Add(new TextBlock
        {
            Text = TimeZoneEntry.FormatTime(utc, entry.WindowsId, _use24Hour, includeSeconds: false),
            FontSize = 14,
            FontWeight = FontWeights.SemiBold,
            Foreground = Brushes.White,
            HorizontalAlignment = HorizontalAlignment.Right
        });
        right.Children.Add(new TextBlock
        {
            Text = TimeZoneEntry.FormatDate(utc, entry.WindowsId),
            FontSize = 10.5,
            Foreground = new SolidColorBrush(Color.FromRgb(166, 180, 204)),
            HorizontalAlignment = HorizontalAlignment.Right
        });

        Grid.SetColumn(left, 0);
        Grid.SetColumn(right, 1);
        grid.Children.Add(left);
        grid.Children.Add(right);

        var btn = new Button
        {
            Style = (Style)FindResource("GlassButton"),
            HorizontalContentAlignment = HorizontalAlignment.Stretch,
            Margin = new Thickness(0, 0, 0, 6),
            Padding = new Thickness(12, 9, 12, 9),
            Background = new SolidColorBrush(selected ? Color.FromArgb(65, 10, 132, 255) : Color.FromArgb(30, 255, 255, 255)),
            Content = grid
        };
        btn.Click += (_, _) =>
        {
            SelectedWindowsTimeZoneId = entry.WindowsId;
            DialogResult = true;
            Close();
        };
        return btn;
    }
}
