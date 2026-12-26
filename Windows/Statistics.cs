using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using Microsoft.Win32;

namespace TokenEyes;

partial class Dashboard
{
    void ConfigureProBadge(Border badge)
    {
        var key = System.Security.Cryptography.SHA256.HashData(System.Text.Encoding.UTF8.GetBytes(data.Account));
        var path = prefs + ".pro-" + Convert.ToHexString(key);
        string[] labels = ["Pro", "Pro10×", "Pro20×", "Pro50×"];
        string[] prices = ["不指定倍数", "$100", "$200", "$500"];
        var selectedLabel = "Pro";
        try
        {
            if (File.Exists(path) && File.ReadAllText(path) is string saved && labels.Contains(saved))
                selectedLabel = saved;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { }

        badge.Child = LabelText(selectedLabel, 12, Mint, true);
        badge.Cursor = System.Windows.Input.Cursors.Hand;
        badge.ToolTip = "本机只识别到 Pro，点击设置显示倍数。此设置不会更改订阅。";
        var menu = CardMenu();
        menu.PlacementTarget = badge;
        menu.Placement = PlacementMode.Bottom;
        for (int i = 0; i < labels.Length; i++)
        {
            var label = labels[i];
            var item = new MenuItem { Header = label, Tag = prices[i], IsChecked = label == selectedLabel };
            item.Click += (_, _) =>
            {
                try
                {
                    Directory.CreateDirectory(System.IO.Path.GetDirectoryName(path)!);
                    File.WriteAllText(path, label);
                    Draw();
                }
                catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
                {
                    MessageBox.Show(this, "无法保存显示倍数，请检查本地目录权限。", "TokenEyes");
                }
            };
            menu.Items.Add(item);
        }
        badge.MouseLeftButtonUp += (_, _) => menu.IsOpen = true;
    }

    void Draw()
    {
        dark = (Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme", 1) as int?) == 0;
        Background = Paint(dark ? "121418" : "F8FAFD");
        var root = new DockPanel { Background = Background };
        root.Children.Add(Sidebar());
        var body = new DockPanel { Margin = new Thickness(16) };
        var badge = new Border
        {
            Background = Paint(dark ? "193C39" : "D9F5ED"),
            CornerRadius = new CornerRadius(18),
            Padding = new Thickness(12, 4, 12, 4),
            Child = LabelText(source == 0 && data.Plan != "" ? data.Plan : tools[source], 12, Mint, true)
        };
        if (source == 0 && data.Plan == "Pro") ConfigureProBadge(badge);
        var account = LabelText(source == 0 ? data.Account : names[source], 13, null, true);
        account.Margin = new Thickness(8, 0, 12, 0);
        var header = Line(LabelText(project == null ? "用量概览" : Short(project), 24, null, true), Line(account, badge));
        header.Margin = new Thickness(6, 2, 6, 10);
        DockPanel.SetDock(header, Dock.Top); body.Children.Add(header);
        var footer = Line(LabelText(status, 12, Muted), Line(ActionButton("↻  刷新", () => _ = Refresh()), ActionButton("退出", Quit)));
        footer.Margin = new Thickness(6, 6, 6, 0);
        DockPanel.SetDock(footer, Dock.Bottom); body.Children.Add(footer);
        var content = Stack();
        if (data.Limits.Count > 0)
        {
            var quotas = new UniformGrid { Rows = 1 };
            foreach (var limit in data.Limits) quotas.Children.Add(Quota(limit));
            content.Children.Add(quotas);
        }
        else if (source == 0 && !busy) content.Children.Add(Card(LabelText("暂无额度快照，请在 Codex 登录并完成一次对话后刷新。", 12, Muted)));
        var rows = data.Rows.Where(r => project == null || project == r.Project).ToList();
        var today = DateTime.Today;
        start = period == 0 ? rows.Select(r => r.Day).Append(today).Min() : today.AddDays(1 - period);
        range = rows.Where(r => r.Day >= start && r.Day <= today).ToList();
        days = range.GroupBy(r => r.Day).ToDictionary(g => g.Key, g => Sum(g));
        if (selected.HasValue && !days.ContainsKey(selected.Value)) selected = null;
        var cards = new UniformGrid { Rows = 1 };
        cards.Children.Add(Summary("今日用量", days.GetValueOrDefault(today)));
        cards.Children.Add(Summary(period == 0 ? "全部时段" : Period(period), Sum(range)));
        cards.Children.Add(Summary("本机累计", Sum(rows)));
        content.Children.Add(cards);
        var periods = new StackPanel { Orientation = Orientation.Horizontal };
        foreach (int n in new[] { 7, 30, 0 }) periods.Children.Add(ActionButton(Period(n), () => { period = n; selected = null; Draw(); }, period == n));
        chart = new Grid { Height = 174, Margin = new Thickness(0, 12, 0, 10) };
        models = Stack();
        Plot();
        content.Children.Add(Card(Stack(Line(LabelText("Token 用量趋势", 15, null, true), periods), chart, models)));
        string note = source == 0 ? "仅统计本机匹配账号的 Codex 会话，输入含缓存。" : "仅统计本机可识别的 " + tools[source] + " 日志，可能包含多个账号。";
        if (data.Snapshot != default) note += "额度快照 " + data.Snapshot.ToString("MM/dd HH:mm") + "。";
        var hint = LabelText(note, 11, Muted);
        hint.TextWrapping = TextWrapping.Wrap; hint.Margin = new Thickness(8, 4, 8, 4);
        content.Children.Add(hint);
        if (data.Partial) content.Children.Add(LabelText("  部分记录无法读取或匹配，统计可能不完整。", 12, Brushes.DarkOrange));
        body.Children.Add(new ScrollViewer { Content = content, VerticalScrollBarVisibility = ScrollBarVisibility.Auto });
        root.Children.Add(body);
        Content = root;
    }

    void Plot()
    {
        chart.Children.Clear(); models.Children.Clear();
        int count = (DateTime.Today - start).Days + 1;
        int ticks = 4;
        double raw = Math.Max(1, days.Values.Select(t => t.Total).DefaultIfEmpty().Max() / (double)ticks);
        double unit = Math.Pow(10, Math.Floor(Math.Log10(raw)));
        var peak = Math.Ceiling(raw / unit) * unit * ticks;
        double height = chart.Height - 22;
        for (int i = 0; i <= ticks; i++)
        {
            var n = (long)(peak * i / ticks);
            var tick = LabelText(Number(n), 10, Muted);
            tick.Width = 62; tick.ToolTip = $"{n:N0} Tokens";
            var line = Line(new Border { Height = 1, Background = Edge, Margin = new Thickness(0, 0, 7, 0) }, tick);
            line.VerticalAlignment = VerticalAlignment.Top;
            line.Margin = new Thickness(0, height * (1 - i / (double)ticks) - 9, 0, 0);
            chart.Children.Add(line);
        }
        var plot = new Grid { Margin = new Thickness(0, 0, 69, 22) };
        chart.Children.Add(plot);
        void Layout()
        {
            plot.Children.Clear();
            if (plot.ActualWidth <= 0) return;
            var width = plot.ActualWidth / count;
            foreach (var (date, tokens) in days)
            {
                var bar = new Border
                {
                    Background = date == selected ? Accent : Paint(dark ? "3B82F6" : "60A5FA"),
                    Height = Math.Max(2, height * tokens.Total / peak),
                    Width = Math.Max(1, width * .68),
                    VerticalAlignment = VerticalAlignment.Bottom,
                    CornerRadius = new CornerRadius(4, 4, 0, 0)
                };
                var hit = ActionButton("", () => { selected = selected == date ? null : date; Plot(); });
                hit.Content = new Border { Child = bar, Background = Brushes.Transparent, Height = height, Width = width };
                hit.HorizontalAlignment = HorizontalAlignment.Left;
                hit.Margin = new Thickness(width * (date - start).Days, 0, 0, 0);
                hit.ToolTip = date.ToString("yyyy/MM/dd") + "\n" + tokens.Detail;
                hit.MouseEnter += (_, _) => bar.Opacity = .72;
                hit.MouseLeave += (_, _) => bar.Opacity = 1;
                plot.Children.Add(hit);
            }
            int labels = Math.Min(count, 5);
            for (int i = 0; i < labels; i++)
            {
                var offset = (int)Math.Round((count - 1) * i / (double)Math.Max(1, labels - 1));
                var text = LabelText(start.AddDays(offset).ToString("MM/dd"), 10, Muted);
                text.HorizontalAlignment = HorizontalAlignment.Left;
                text.VerticalAlignment = VerticalAlignment.Top;
                text.Margin = new Thickness(Math.Max(0, Math.Min(plot.ActualWidth - 31, (offset + .5) * width - 15)), height + 2, 0, -22);
                plot.Children.Add(text);
            }
        }
        plot.SizeChanged += (_, _) => Layout();
        if (days.Count == 0)
        {
            var empty = LabelText(busy ? "正在读取本机记录…" : "该时段暂无用量记录", 13, Muted);
            empty.HorizontalAlignment = HorizontalAlignment.Center;
            chart.Children.Add(empty);
        }
        var heading = LabelText("模型用量", 13, null, true);
        models.Children.Add(Line(heading, LabelText("Token", 12, Muted, true)));
        foreach (var g in range.Where(r => selected == null || r.Day == selected).GroupBy(r => r.Model).OrderByDescending(g => Sum(g).Total))
        {
            var sum = Sum(g);
            var row = Line(LabelText(g.Key), LabelText(Number(sum.Total), 13, null, true));
            row.ToolTip = g.Key + "\n" + sum.Detail;
            models.Children.Add(new Border { Child = row, BorderBrush = Edge, BorderThickness = new Thickness(0, 1, 0, 0), Padding = new Thickness(0, 5, 0, 5) });
        }
    }

    void Preview()
    {
        source = 0;
        enabled.Clear();
        enabled.Add(0);
        foreach (bool night in new[] { false, true })
        {
            dark = night;
            var settings = SettingsOptions();
            ((MenuItem)settings.Items[0]).IsChecked = true;
            var bmp = new RenderTargetBitmap(260, 550, 96, 96, PixelFormats.Pbgra32);
            double y = 0;
            foreach (var menu in new[] { SourceOptions(), settings, TrayOptions() })
            {
                menu.Measure(new Size(260, 320));
                menu.Arrange(new Rect(0, y, 260, menu.DesiredSize.Height));
                menu.UpdateLayout();
                bmp.Render(menu);
                y += menu.DesiredSize.Height;
            }
            var png = new PngBitmapEncoder();
            png.Frames.Add(BitmapFrame.Create(bmp));
            using var output = File.Create(night ? "menu-dark.png" : "menu-light.png");
            png.Save(output);
        }
        data.Limits = [new(300, 23, DateTime.Now.AddHours(2)), new(10080, 65, DateTime.Now.AddDays(3))];
        data.Snapshot = DateTime.Now;
        data.Account = "demo@example.com";
        data.Plan = "Plus";
        for (int i = 0; i < 7; i++) data.Rows.Add(new(DateTime.Today.AddDays(-i), "Demo", i % 2 == 0 ? "Model A" : "Model B", new(12000 + 10000 * (i * 3 % 7), 3400, 15400 + 10000 * (i * 3 % 7))));
        Draw();
        var view = (FrameworkElement)Content;
        var size = new Size(990, 780);
        view.Measure(size); view.Arrange(new Rect(size)); view.UpdateLayout();
        var bitmap = new RenderTargetBitmap((int)size.Width, (int)size.Height, 96, 96, PixelFormats.Pbgra32);
        bitmap.Render(view);
        var encoder = new PngBitmapEncoder();
        encoder.Frames.Add(BitmapFrame.Create(bitmap));
        using var file = File.Create("dashboard.png");
        encoder.Save(file);
        foreach (var (tag, expected) in new[] {
            (VersionText, UpdateStatus.Current), ("0.0.1", UpdateStatus.Current),
            ("v99.0.0", UpdateStatus.Available), ("invalid", UpdateStatus.Failed) })
        {
            SetStatus(CompareTag(tag));
            if (updateStatus != expected) throw new InvalidOperationException("Version comparison");
        }
        var bars = ((Grid)chart.Children.OfType<Grid>().Single()).Children.OfType<Button>().ToList();
        if (bars.Count != 7) throw new InvalidOperationException("Chart layout");
        bars.First().RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
        if (selected == null || models.Children.Count != 2) throw new InvalidOperationException("Day filter");
        bars.First().RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
        if (selected != null || models.Children.Count != 3) throw new InvalidOperationException("Clear day filter");
    }
}
