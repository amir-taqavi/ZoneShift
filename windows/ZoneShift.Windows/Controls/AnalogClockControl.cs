using System;
using System.Windows;
using System.Windows.Media;
using ZoneShift.Windows.Models;

namespace ZoneShift.Windows.Controls;

public sealed class AnalogClockControl : FrameworkElement
{
    public static readonly DependencyProperty WindowsTimeZoneIdProperty =
        DependencyProperty.Register(nameof(WindowsTimeZoneId), typeof(string), typeof(AnalogClockControl),
            new FrameworkPropertyMetadata(TimeZoneInfo.Local.Id, FrameworkPropertyMetadataOptions.AffectsRender));

    public static readonly DependencyProperty UtcTimeProperty =
        DependencyProperty.Register(nameof(UtcTime), typeof(DateTime), typeof(AnalogClockControl),
            new FrameworkPropertyMetadata(DateTime.UtcNow, FrameworkPropertyMetadataOptions.AffectsRender));

    public static readonly DependencyProperty ShowSecondsHandProperty =
        DependencyProperty.Register(nameof(ShowSecondsHand), typeof(bool), typeof(AnalogClockControl),
            new FrameworkPropertyMetadata(true, FrameworkPropertyMetadataOptions.AffectsRender));

    public string WindowsTimeZoneId
    {
        get => (string)GetValue(WindowsTimeZoneIdProperty);
        set => SetValue(WindowsTimeZoneIdProperty, value);
    }

    public DateTime UtcTime
    {
        get => (DateTime)GetValue(UtcTimeProperty);
        set => SetValue(UtcTimeProperty, value);
    }

    public bool ShowSecondsHand
    {
        get => (bool)GetValue(ShowSecondsHandProperty);
        set => SetValue(ShowSecondsHandProperty, value);
    }

    protected override void OnRender(DrawingContext dc)
    {
        base.OnRender(dc);
        double size = Math.Min(ActualWidth, ActualHeight);
        if (size <= 4) return;

        var center = new Point(ActualWidth / 2.0, ActualHeight / 2.0);
        double radius = size / 2.0 - 1.0;

        var phase = TimeZoneEntry.GetDayPhase(UtcTime, WindowsTimeZoneId);
        bool isNight = phase == DayPhase.Night;
        var local = TimeZoneEntry.ConvertUtc(UtcTime, WindowsTimeZoneId);

        var faceBrush = isNight
            ? new SolidColorBrush(Color.FromRgb(26, 32, 48))
            : new SolidColorBrush(Color.FromRgb(245, 247, 252));
        var rimPen = new Pen(new SolidColorBrush(isNight ? Color.FromArgb(60, 255, 255, 255) : Color.FromArgb(40, 0, 0, 0)), 1.0);
        dc.DrawEllipse(faceBrush, rimPen, center, radius, radius);

        var tickBrush = new SolidColorBrush(isNight ? Color.FromArgb(170, 255, 255, 255) : Color.FromArgb(145, 20, 24, 34));
        for (int i = 0; i < 12; i++)
        {
            double angle = i * (Math.PI / 6.0) - Math.PI / 2.0;
            bool major = i % 3 == 0;
            double inner = radius * (major ? 0.72 : 0.82);
            double outer = radius * 0.90;
            var p1 = new Point(center.X + Math.Cos(angle) * inner, center.Y + Math.Sin(angle) * inner);
            var p2 = new Point(center.X + Math.Cos(angle) * outer, center.Y + Math.Sin(angle) * outer);
            dc.DrawLine(new Pen(tickBrush, major ? 1.5 : 0.85), p1, p2);
        }

        var primaryBrush = new SolidColorBrush(isNight ? Colors.White : Color.FromRgb(22, 26, 36));

        double hour = local.Hour % 12 + local.Minute / 60.0;
        double hourAngle = (hour / 12.0) * 2.0 * Math.PI - Math.PI / 2.0;
        var hourPen = new Pen(primaryBrush, Math.Max(1.8, size * 0.05))
        {
            StartLineCap = PenLineCap.Round,
            EndLineCap = PenLineCap.Round
        };
        dc.DrawLine(hourPen, center, new Point(
            center.X + Math.Cos(hourAngle) * radius * 0.48,
            center.Y + Math.Sin(hourAngle) * radius * 0.48));

        double minute = local.Minute + local.Second / 60.0;
        double minAngle = (minute / 60.0) * 2.0 * Math.PI - Math.PI / 2.0;
        var minPen = new Pen(primaryBrush, Math.Max(1.3, size * 0.036))
        {
            StartLineCap = PenLineCap.Round,
            EndLineCap = PenLineCap.Round
        };
        dc.DrawLine(minPen, center, new Point(
            center.X + Math.Cos(minAngle) * radius * 0.70,
            center.Y + Math.Sin(minAngle) * radius * 0.70));

        var orangeBrush = new SolidColorBrush(Color.FromRgb(255, 149, 0));
        if (ShowSecondsHand)
        {
            double secAngle = (local.Second / 60.0) * 2.0 * Math.PI - Math.PI / 2.0;
            var secPen = new Pen(orangeBrush, 1.1)
            {
                StartLineCap = PenLineCap.Round,
                EndLineCap = PenLineCap.Round
            };
            dc.DrawLine(secPen,
                new Point(center.X - Math.Cos(secAngle) * radius * 0.16, center.Y - Math.Sin(secAngle) * radius * 0.16),
                new Point(center.X + Math.Cos(secAngle) * radius * 0.78, center.Y + Math.Sin(secAngle) * radius * 0.78));
        }

        double dotR = Math.Max(1.8, size * 0.05);
        dc.DrawEllipse(orangeBrush, null, center, dotR, dotR);
    }
}
