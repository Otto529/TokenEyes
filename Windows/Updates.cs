using System.Diagnostics;
using System.Net.Http;
using System.Text.Json;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

namespace TokenEyes;

partial class Dashboard
{
    const string Releases = "https://github.com/Otto529/TokenEyes/releases/latest";
    const string Latest = "https://api.github.com/repos/Otto529/TokenEyes/releases/latest";
    static readonly Version Installed = typeof(Dashboard).Assembly.GetName().Version!;
    static readonly string VersionText = "v" + Installed.ToString(3);
    static readonly HttpClient Client = new() { Timeout = TimeSpan.FromSeconds(12) };
    readonly DispatcherTimer updateTimer = new() { Interval = TimeSpan.FromHours(1) };
    string UpdatePath => System.IO.Path.Combine(System.IO.Path.GetDirectoryName(prefs)!, "updates.json");
    class UpdateSettings
    {
        public bool Automatic { get; set; } = true;
        public string? Tag { get; set; }
        public DateTime CheckedUtc { get; set; }
    }
    UpdateSettings updates = new();
    enum UpdateStatus { Idle, Checking, Current, Available, Failed }
    UpdateStatus updateStatus;
    Button? versionButton;
    TextBlock? versionLabel;
    System.Windows.Shapes.Ellipse? indicator;

    static UpdateStatus CompareTag(string? tag)
    {
        if (tag == null || tag.Contains('\0')) return UpdateStatus.Failed;
        return Core.tokeneyes_update_available(VersionText, tag) switch
        {
            0 => UpdateStatus.Current,
            1 => UpdateStatus.Available,
            _ => UpdateStatus.Failed
        };
    }

    void StartUpdates()
    {
        try
        {
            if (File.Exists(UpdatePath))
                updates = JsonSerializer.Deserialize<UpdateSettings>(File.ReadAllText(UpdatePath)) ?? new();
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or JsonException) { }
        updateTimer.Tick += (_, _) => CheckIfDue();
        updateTimer.Start();
        CheckIfDue();
    }

    void SaveUpdates()
    {
        try
        {
            Directory.CreateDirectory(System.IO.Path.GetDirectoryName(prefs)!);
            File.WriteAllText(UpdatePath, JsonSerializer.Serialize(updates));
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            if (IsVisible) MessageBox.Show(this, "无法保存更新设置，请检查本地目录权限。", "TokenEyes");
        }
    }

    void CheckIfDue()
    {
        if (!updates.Automatic || updateStatus == UpdateStatus.Checking) return;
        var age = DateTime.UtcNow - updates.CheckedUtc;
        var cached = CompareTag(updates.Tag);
        if (age.TotalHours is >= 0 and < 24 && cached != UpdateStatus.Failed)
        {
            if (updateStatus == UpdateStatus.Idle) SetStatus(cached);
            return;
        }
        _ = CheckUpdates();
    }

    async Task CheckUpdates()
    {
        if (updateStatus == UpdateStatus.Checking) return;
        SetStatus(UpdateStatus.Checking);
        try
        {
            using var request = new HttpRequestMessage(HttpMethod.Get, Latest);
            request.Headers.UserAgent.ParseAdd("TokenEyes/" + Installed.ToString(3));
            using var response = await Client.SendAsync(request);
            response.EnsureSuccessStatusCode();
            using var json = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
            var tag = json.RootElement.TryGetProperty("tag_name", out var name) && name.ValueKind == JsonValueKind.String
                ? name.GetString() : null;
            var result = CompareTag(tag);
            SetStatus(result);
            if (result == UpdateStatus.Failed) return;
            updates.Tag = tag;
            updates.CheckedUtc = DateTime.UtcNow;
            SaveUpdates();
        }
        catch (Exception ex) when (ex is HttpRequestException or OperationCanceledException or JsonException)
        {
            SetStatus(UpdateStatus.Failed);
        }
    }

    Button VersionButton()
    {
        versionLabel = LabelText("", 11, Muted);
        indicator = new() { Width = 8, Height = 8, Margin = new Thickness(0, 0, 6, 0) };
        var state = new StackPanel { Orientation = Orientation.Horizontal };
        state.Children.Add(indicator);
        state.Children.Add(versionLabel);
        versionButton = ActionButton(Line(LabelText(VersionText, 12, Muted), state), () =>
        {
            if (updateStatus == UpdateStatus.Available) OpenReleases();
            else _ = CheckUpdates();
        });
        SetStatus(updateStatus);
        return versionButton;
    }

    void SetStatus(UpdateStatus value)
    {
        updateStatus = value;
        if (versionButton == null || indicator == null || versionLabel == null) return;
        (versionLabel.Text, indicator.Fill) = value switch
        {
            UpdateStatus.Current => ("已是最新版本", Paint("24B67B")),
            UpdateStatus.Available => ("有新版本", Paint("EF5350")),
            UpdateStatus.Checking => ("正在检查…", Muted),
            UpdateStatus.Failed => ("检查失败", Muted),
            _ => ("检查更新", Muted)
        };
        versionButton.IsEnabled = value != UpdateStatus.Checking;
        versionButton.ToolTip = value == UpdateStatus.Available ?
            "前往 GitHub 查看正式版本，可能仅提供 macOS 下载" : "检查 TokenEyes 最新正式版本";
    }

    void OpenReleases()
    {
        try { Process.Start(new ProcessStartInfo(Releases) { UseShellExecute = true }); }
        catch (System.ComponentModel.Win32Exception) { MessageBox.Show("无法打开浏览器，请访问 " + Releases); }
    }

    void About()
    {
        var dialog = new Window
        {
            Owner = this, Title = "关于 TokenEyes", WindowStartupLocation = WindowStartupLocation.CenterOwner,
            ResizeMode = ResizeMode.NoResize, SizeToContent = SizeToContent.WidthAndHeight,
            ShowInTaskbar = false, Background = Background, FontFamily = FontFamily
        };
        var logo = new Image { Source = new BitmapImage(new Uri("pack://application:,,,/icon.png")), Width = 64, Height = 64 };
        var body = Stack(logo, LabelText("TokenEyes", 22, null, true),
            LabelText("Windows 预览版  ·  " + VersionText, 13, Muted),
            LabelText("本机 AI Token 用量统计  ·  MIT 许可", 12, Muted),
            ActionButton("GitHub 发布页 ↗", OpenReleases, true), ActionButton("关闭", dialog.Close));
        body.Margin = new Thickness(36, 20, 36, 16);
        foreach (FrameworkElement item in body.Children)
        {
            item.HorizontalAlignment = HorizontalAlignment.Center;
            item.Margin = new Thickness(0, 4, 0, 4);
        }
        dialog.Content = body;
        dialog.ShowDialog();
    }
}
