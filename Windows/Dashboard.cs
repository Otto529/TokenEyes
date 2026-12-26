using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Microsoft.Win32;
using Forms = System.Windows.Forms;
using PathShape = System.Windows.Shapes.Path;

namespace TokenEyes;

partial class Dashboard : Window
{
    readonly string[] names = ["ChatGPT", "Gemini", "Claude", "腾讯"];
    readonly string[] tools = ["Codex", "Antigravity", "Claude Code", "WorkBuddy"];
    readonly string[] glyphs = ["\uE8BD", "\uE734", "\uE706", "\uE821"];
    readonly string home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
    readonly string prefs = System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "TokenEyes", "sources");
    readonly HashSet<int> enabled = [0];
    readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromMinutes(5) };
    Forms.NotifyIcon? tray;
    ContextMenu? trayMenu;
    int source, period = 7;
    string? project;
    DateTime? selected;
    Usage data = new();
    string status = "未更新";
    bool busy, dark;
    Grid chart = new();
    StackPanel models = new();
    Dictionary<DateTime, Tokens> days = new();
    DateTime start;
    List<Entry> range = new();
    static Brush Paint(string hex) => (Brush)new BrushConverter().ConvertFromString("#" + hex)!;
    Brush MainText => Paint(dark ? "F4F6FB" : "192334");
    Brush Muted => Paint(dark ? "A6B0C0" : "637083");
    Brush Surface => Paint(dark ? "22252C" : "FFFFFF");
    Brush Edge => Paint(dark ? "373D47" : "E2E7EF");
    Brush Accent => Paint(dark ? "93C5FD" : "2563EB");
    Brush Highlight => Paint(dark ? "233C60" : "E1EEFF");
    Brush Mint => Paint(dark ? "64E2BD" : "006F5E");

    [STAThread]
    static void Main(string[] args)
    {
        // Portable copies do not block maintenance of an installed copy.
        using var running = File.Exists(System.IO.Path.Combine(AppContext.BaseDirectory, "TokenEyes.install"))
            ? new System.Threading.Mutex(false, @"Local\TokenEyes-22E1893D-Installed") : null;
        var app = new Application();
        try
        {
            if (Core.tokeneyes_update_available(VersionText, VersionText) != 0)
                throw new BadImageFormatException();
        }
        catch (Exception ex) when (ex is DllNotFoundException or EntryPointNotFoundException or BadImageFormatException)
        {
            MessageBox.Show("无法加载统计核心 tokeneyes_core.dll，请重新安装或完整解压 Windows x64 版。", "TokenEyes");
            Environment.ExitCode = 1;
            return;
        }
        var window = new Dashboard();
        if (args.Contains("--preview")) { window.Preview(); return; }
        if (args.Contains("--smoke-test"))
            window.ContentRendered += async (_, _) =>
            {
                await Task.Delay(200);
                window.Close();
                if (window.IsVisible || window.tray?.Visible != true) throw new InvalidOperationException();
                window.ShowTrayMenu();
                await Task.Delay(250);
                if (window.trayMenu?.IsOpen != true || window.IsVisible) throw new InvalidOperationException();
                window.trayMenu.IsOpen = false;
                await Task.Delay(150);
                if (window.trayMenu.IsOpen) throw new InvalidOperationException();
                window.ShowHome();
                if (!window.IsVisible || !window.ShowInTaskbar) throw new InvalidOperationException();
                window.Quit();
            };
        app.Run(window);
    }

    Dashboard()
    {
        Title = "TokenEyes";
        FontFamily = new FontFamily("Segoe UI, Microsoft YaHei UI");
        FontSize = 13;
        UseLayoutRounding = true;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        Width = Math.Min(990, SystemParameters.WorkArea.Width);
        Height = Math.Min(805, SystemParameters.WorkArea.Height);
        MinWidth = 830; MinHeight = 540;
        try
        {
            if (File.Exists(prefs))
                foreach (var s in File.ReadLines(prefs))
                    if (int.TryParse(s, out int i) && i >= 0 && i < 4) { enabled.Add(i); source = i; }
        }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
        Loaded += (_, _) =>
        {
            if (tray != null) return;
            tray = new Forms.NotifyIcon { Text = "TokenEyes", Icon = System.Drawing.Icon.ExtractAssociatedIcon(Environment.ProcessPath!), Visible = true };
            tray.MouseClick += (_, e) =>
            {
                if (e.Button == Forms.MouseButtons.Left) ShowHome();
                else if (e.Button == Forms.MouseButtons.Right) ShowTrayMenu();
            };
            timer.Tick += async (_, _) => await Refresh();
            timer.Start();
            StartUpdates();
            _ = Refresh();
        };
        Closing += (_, e) => { if (tray != null && !exiting) { e.Cancel = true; Hide(); } };
        Application.Current.Exit += (_, _) => { timer.Stop(); tray?.Dispose(); };
        PreviewKeyDown += (_, e) =>
        {
            if (Keyboard.Modifiers == ModifierKeys.Control)
            {
                if (e.Key == Key.R) _ = Refresh();
                if (e.Key == Key.D1) ShowHome();
                if (e.Key == Key.Q) Quit();
            }
            if (e.Key is Key.Left or Key.Right && days.Count > 0)
            {
                var dates = days.Keys.Order().ToArray();
                int index = selected == null ? dates.Length - 1 :
                    Math.Clamp(Array.IndexOf(dates, selected.Value) + (e.Key == Key.Left ? -1 : 1), 0, dates.Length - 1);
                selected = dates[index]; Plot(); e.Handled = true;
            }
        };
    }

    ContextMenu TrayOptions()
    {
        var menu = CardMenu();
        menu.Placement = PlacementMode.MousePoint;
        var homeItem = new MenuItem { Icon = "\uE80F", Header = "打开主页" };
        homeItem.Click += (_, _) => ShowHome();
        var refresh = new MenuItem { Icon = "\uE72C", Header = busy ? "正在刷新…" : "刷新", IsEnabled = !busy };
        refresh.Click += async (_, _) => await Refresh();
        var quit = new MenuItem { Icon = "\uE7E8", Header = "退出" };
        quit.Click += (_, _) => Quit();
        menu.Items.Add(homeItem);
        menu.Items.Add(refresh);
        menu.Items.Add(quit);
        return menu;
    }

    [System.Runtime.InteropServices.DllImport("user32.dll")]
    static extern bool SetForegroundWindow(IntPtr handle);

    void ShowTrayMenu()
    {
        if (trayMenu != null) trayMenu.IsOpen = false;
        trayMenu = TrayOptions();
        trayMenu.IsOpen = true;
        // Give the popup focus for outside clicks and Escape while the dashboard is hidden.
        if (PresentationSource.FromVisual(trayMenu) is System.Windows.Interop.HwndSource popup)
            SetForegroundWindow(popup.Handle);
    }

    bool exiting;
    void Quit() { exiting = true; Application.Current.Shutdown(); }
    void ShowHome()
    {
        if (WindowState == WindowState.Minimized) WindowState = WindowState.Normal;
        Show(); Activate();
    }

    async Task Refresh()
    {
        if (busy) return;
        busy = true; status = "正在更新…"; Draw();
        try
        {
            data = await Task.Run(() => Usage.Read(source, home));
            status = "更新于 " + DateTime.Now.ToString("MM/dd HH:mm");
            if (!data.Rows.Any(r => r.Project == project)) project = null;
        }
        catch (Exception) { status = "读取失败，请检查本机日志"; }
        finally { busy = false; Draw(); }
    }

    void Choose(int i)
    {
        if (busy) return;
        enabled.Add(i);
        source = i; project = null; selected = null; data = new();
        try
        {
            Directory.CreateDirectory(System.IO.Path.GetDirectoryName(prefs)!);
            File.WriteAllLines(prefs, enabled.Where(x => x != i).Append(i).Select(x => x.ToString()));
        }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
        _ = Refresh();
    }

    TextBlock LabelText(string text, double size = 13, Brush? color = null, bool bold = false) =>
        new()
        {
            Text = text,
            FontSize = size,
            Foreground = color ?? MainText,
            FontWeight = bold ? FontWeights.SemiBold : FontWeights.Normal,
            TextTrimming = TextTrimming.CharacterEllipsis,
            VerticalAlignment = VerticalAlignment.Center,
            Margin = new Thickness(0, 2, 0, 2)
        };

    static StackPanel Stack(params UIElement[] children)
    {
        var panel = new StackPanel();
        foreach (var c in children) panel.Children.Add(c);
        return panel;
    }
    static DockPanel Line(UIElement left, UIElement right)
    {
        var row = new DockPanel();
        DockPanel.SetDock(right, Dock.Right);
        row.Children.Add(right); row.Children.Add(left);
        return row;
    }
    Border Card(UIElement child, int pad = 15) => new()
    {
        Child = child,
        Background = Surface,
        BorderBrush = Edge,
        BorderThickness = new Thickness(1),
        CornerRadius = new CornerRadius(17),
        Padding = new Thickness(pad),
        Margin = new Thickness(6)
    };
    Button ActionButton(object content, Action click, bool active = false)
    {
        var box = new Border
        {
            CornerRadius = new CornerRadius(9),
            Background = active ? Highlight : Brushes.Transparent,
            Padding = new Thickness(10, 7, 10, 7),
            Child = content is UIElement ui ? ui : LabelText(content.ToString()!, 13, active ? Accent : MainText, active)
        };
        var b = new Button
        {
            Content = box,
            Cursor = Cursors.Hand,
            HorizontalContentAlignment = HorizontalAlignment.Stretch,
            Template = new ControlTemplate(typeof(Button)) { VisualTree = new FrameworkElementFactory(typeof(ContentPresenter)) }
        };
        b.MouseEnter += (_, _) => box.Background = active ? Highlight : Edge;
        b.MouseLeave += (_, _) => box.Background = active ? Highlight : Brushes.Transparent;
        b.Click += (_, _) => click();
        return b;
    }
    ContextMenu CardMenu()
    {
        var menu = (ContextMenu)Application.LoadComponent(new Uri("/TokenEyes;component/CardMenu.xaml", UriKind.Relative));
        menu.Resources["Surface"] = Surface;
        menu.Resources["Edge"] = Edge;
        menu.Resources["MainText"] = MainText;
        menu.Resources["Muted"] = Muted;
        menu.Resources["Highlight"] = Highlight;
        menu.Resources["Accent"] = Accent;
        return menu;
    }

    ContextMenu SourceOptions()
    {
        var menu = CardMenu();
        foreach (int i in Enumerable.Range(0, 4))
        {
            var item = new MenuItem { Icon = glyphs[i], Header = names[i], Tag = tools[i], IsChecked = i == source, IsEnabled = i != source && !busy };
            item.Click += (_, _) => Choose(i);
            menu.Items.Add(item);
        }
        return menu;
    }

    Button SourceMenu()
    {
        var menu = SourceOptions();
        Button? button = null;
        button = ActionButton("＋  添加", () =>
        {
            menu.PlacementTarget = button; menu.Placement = PlacementMode.Bottom; menu.IsOpen = true;
        });
        return button;
    }
    static string Number(long n) => n >= 1_000_000_000 ? $"{n / 1e9:0.##}B" : n > 1_000_000 ? $"{n / 1e6:0.##}M" : n.ToString("N0");
    static Tokens Sum(IEnumerable<Entry> rows) => rows.Aggregate(default(Tokens), (t, r) => t + r.Count);
    static string Short(string path) => path.TrimEnd('/', '\\').Split('/', '\\').Last();
    string Period(int n) => n == 0 ? "全部" : $"近 {n} 天";
    Border Summary(string label, Tokens value)
    {
        var card = Card(Stack(LabelText(label, 13, null, true), LabelText(Number(value.Total), 21, null, true),
            LabelText("输入  " + Number(value.Input), 13, Mint),
            LabelText("输出  " + Number(value.Output), 13, Paint(dark ? "BBA9FF" : "6155C6"))));
        card.ToolTip = value.Detail;
        return card;
    }

    Border Quota(Limit limit)
    {
        var pct = 100 - limit.Used;
        var color = Paint(pct > 50 ? "24B67B" : pct < 20 ? "EF5350" : "E9AC28");
        var ring = new Grid { Width = 74, Height = 74, Margin = new Thickness(0, 0, 16, 0) };
        ring.Children.Add(new System.Windows.Shapes.Ellipse { Stroke = color, Opacity = .18, StrokeThickness = 6, Margin = new Thickness(2) });
        if (pct > 0)
        {
            double angle = Math.Min(99.999, pct) * Math.PI / 50;
            var figure = new PathFigure { StartPoint = new Point(37, 5) };
            figure.Segments.Add(new ArcSegment(new Point(37 + 32 * Math.Sin(angle), 37 - 32 * Math.Cos(angle)),
                new Size(32, 32), 0, pct > 50, SweepDirection.Clockwise, true));
            ring.Children.Add(new PathShape
            {
                Data = new PathGeometry([figure]),
                Stroke = color,
                StrokeThickness = 6,
                StrokeStartLineCap = PenLineCap.Round,
                StrokeEndLineCap = PenLineCap.Round
            });
        }
        var value = Stack(LabelText($"{pct:0.#}%", 15, null, true), LabelText("剩余", 11, Muted));
        value.Children.OfType<TextBlock>().Last().HorizontalAlignment = HorizontalAlignment.Center;
        value.HorizontalAlignment = HorizontalAlignment.Center; value.VerticalAlignment = VerticalAlignment.Center;
        ring.Children.Add(value);
        var name = limit.Minutes switch { 300 => "5 小时", 10080 => "每周", 0 => "", _ => limit.Minutes + " 分钟" };
        var title = LabelText($"账号 · {name}额度", 13, null, true);
        var used = LabelText($"已用 {limit.Used:0.#}%", 12, Muted);
        var reset = LabelText(limit.Reset?.ToString("MM/dd HH:mm 重置") ?? "重置时间未知", 12, Muted);
        var delay = limit.Reset - DateTime.Now;
        var countdown = LabelText(delay is TimeSpan t && t > TimeSpan.Zero ? $"{(int)t.TotalHours}小时 {t.Minutes}分后重置" : "等待新记录", 11, Muted);
        var row = new DockPanel();
        row.Children.Add(ring); row.Children.Add(Stack(title, used, reset, countdown));
        return Card(row);
    }

    UIElement Projects()
    {
        var list = Stack();
        void Add(string? path, Tokens count)
        {
            var btn = ActionButton(Line(LabelText(path == null ? "用量概览" : Short(path), 13, project == path ? Accent : null, true),
                LabelText("  " + Number(count.Total), 12, Muted)), () => { project = path; selected = null; Draw(); }, project == path);
            btn.ToolTip = (path ?? "全部项目") + "\n" + count.Detail;
            list.Children.Add(btn);
        }
        Add(null, Sum(data.Rows));
        foreach (var group in data.Rows.GroupBy(r => r.Project).OrderByDescending(g => Sum(g).Total)) Add(group.Key, Sum(group));
        if (data.Rows.Count == 0) list.Children.Add(LabelText("  暂无项目记录", 12, Muted));
        return new ScrollViewer { Content = list, VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
    }

    UIElement Sidebar()
    {
        var icon = new Image { Source = new BitmapImage(new Uri("pack://application:,,,/icon.png")), Width = 34, Height = 34 };
        var brand = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(6, 4, 0, 20) };
        brand.Children.Add(icon); brand.Children.Add(LabelText("  TokenEyes", 21, null, true));
        var top = Stack(brand, LabelText("   AI 模型", 12, Muted, true));
        foreach (var i in enabled.Order())
        {
            var symbol = LabelText(glyphs[i], 16, i == source ? Accent : Muted);
            symbol.FontFamily = new FontFamily("Segoe MDL2 Assets");
            var row = new DockPanel();
            row.Children.Add(symbol);
            row.Children.Add(Line(LabelText("  " + names[i], 14, i == source ? Accent : null, true), LabelText(tools[i], 11, Muted)));
            top.Children.Add(ActionButton(row, () => Choose(i), source == i));
        }
        top.Children.Add(SourceMenu());
        top.Children.Add(new Border { Height = 1, Background = Edge, Margin = new Thickness(7, 12, 7, 12) });
        top.Children.Add(LabelText("   项目 · 累计 Token", 12, Muted, true));
        var panel = new DockPanel();
        DockPanel.SetDock(top, Dock.Top); panel.Children.Add(top);
        var options = SettingsOptions();
        var settings = ActionButton("⚙   设置", () => {
            ((MenuItem)options.Items[0]).IsChecked = timer.IsEnabled;
            options.IsOpen = true;
        });
        options.PlacementTarget = settings;
        options.Placement = PlacementMode.Top;
        var footer = Stack(new Border { Height = 1, Background = Edge, Margin = new Thickness(7, 8, 7, 6) },
            settings, ActionButton("ⓘ   关于 TokenEyes", About), VersionButton());
        DockPanel.SetDock(footer, Dock.Bottom); panel.Children.Add(footer); panel.Children.Add(Projects());
        return new Border
        {
            Width = 226,
            Padding = new Thickness(12, 16, 12, 12),
            Background = dark ? Paint("191C22") : Paint("EDF1F6"),
            BorderBrush = Edge,
            BorderThickness = new Thickness(0, 0, 1, 0),
            Child = panel
        };
    }
    ContextMenu SettingsOptions()
    {
        var options = CardMenu();
        var auto = new MenuItem { Icon = "\uE72C", Header = "每 5 分钟刷新", IsCheckable = true, IsChecked = timer.IsEnabled };
        auto.Click += (_, _) => timer.IsEnabled = auto.IsChecked;
        options.Items.Add(auto);
        var daily = new MenuItem { Icon = "\uE787", Header = "每天自动检查更新", IsCheckable = true, IsChecked = updates.Automatic };
        daily.Click += (_, _) =>
        {
            updates.Automatic = daily.IsChecked;
            SaveUpdates();
            CheckIfDue();
        };
        options.Items.Add(daily);
        var check = new MenuItem { Icon = "\uE895", Header = "检查更新" };
        check.Click += async (_, _) => await CheckUpdates();
        options.Items.Add(check);
        var releases = new MenuItem { Icon = "\uE8A7", Header = "前往 GitHub 发布页" };
        releases.Click += (_, _) => OpenReleases();
        options.Items.Add(releases);
        return options;
    }
}
