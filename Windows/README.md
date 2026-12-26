# TokenEyes  ·  Windows 预览版 v1.2.0

适用于 Windows 10/11 x64。推荐运行 TokenEyes-1.2.0-Windows-x64-Setup.exe，内含 .NET 8 桌面运行时和 Rust 统计核心，无需联网安装依赖。安装程序未签名。

- 首次安装可选择专用目录。默认安装到当前用户的 %LOCALAPPDATA%\Programs\TokenEyes，创建开始菜单入口，可选桌面快捷方式。
- 从托盘退出后，再次运行安装程序可选择原路径重新安装或卸载。也可从 Windows 的“已安装的应用”卸载。卸载保留个人偏好和 AI 工具的会话记录。
- 手动解压的便携版没有安装记录，请先退出并使用不同的安装目录。旧 ZIP 版仍需 .NET 8 Desktop Runtime（x64）。

- 点击左侧项目查看用量，选择近 7 天、近 30 天或全部。悬停柱子可看详细数字，点击可筛选当天模型，再次点击清除。左右方向键切换有记录的日期。
- 关闭窗口后驻留系统托盘。左击图标直接恢复主页，右击可打开主页、刷新或退出。快捷键为 Ctrl+1、Ctrl+R、Ctrl+Q。
- 默认每五分钟重新读取本地日志。设置可在本次运行期间暂停自动刷新。添加的来源和最后选中的来源保存在 %LOCALAPPDATA%\TokenEyes\sources。
- 右上角显示本机 Codex 登录信息中的套餐，缺失时参考额度快照。如果仅识别到 Pro，点击标签可按账号手动选择显示倍数，偏好保存在 %LOCALAPPDATA%\TokenEyes 下。倍数为自定义显示，不代表实际账单或剩余额度。

## 数据与限制

默认每天向 GitHub 查询 TokenEyes 最新正式版本。设置中可关闭自动检查或手动检查。左下角绿色表示未发现更新，红色表示有新版，灰色表示尚未确认。发布页可能只有 macOS 下载，程序不会自动下载或安装。检查偏好和最近成功查询的版本及时间保存在 %LOCALAPPDATA%\TokenEyes\updates.json。日志和登录文件仅在本机读取，不随请求发送。以下路径相对于用户主目录。

| 来源 | 支持范围 |
| --- | --- |
| Codex | 从 .codex/auth.json 读取本机身份，按可用账号和用户标识匹配 sessions 和 archived_sessions 下的 JSONL。无身份标识的旧记录会跳过。按累计用量差值统计，额度来自最近一次日志快照，重置后须等待新记录。 |
| Claude Code | .claude/projects 下的 JSONL，按消息 ID 去重，输入包含缓存。 |
| Gemini | 读取 .gemini 下 antigravity、antigravity-ide 和 antigravity-cli 的 history.jsonl 及 brain 目录中的 transcript.jsonl，仅统计 Gemini 的 PLANNER_RESPONSE。 |
| WorkBuddy | 读取 .workbuddy/projects 中带 providerData.usage 的助手消息，并只读查询 workbuddy.db。 |

除 Codex 外可能包含多个本机账号。不同客户端版本的记录格式可能导致漏计。Windows 版尚未支持额外账号登录、在线额度查询及 WorkBuddy 积分与上下文展示。

## 从源码构建

使用 .NET 8 SDK、稳定版 Rust x64 和配套的 C 编译工具（MSVC 需要 Visual Studio C++ 构建工具及 Windows SDK）。在仓库根目录执行以下 PowerShell 命令。MSBuild 会按 Cargo.lock 编译并复制共享核心。

```powershell
cargo test --manifest-path core/Cargo.toml --locked --release
dotnet run --project Windows/Checks -c Release
dotnet run --project Windows/Checks -c Release -- --bench
dotnet publish Windows -c Release -o Windows/Release -p:DebugType=None
```

生成离线安装包还需 Inno Setup 6.7。在仓库根目录运行 ./Windows/installer/build.ps1。输出位于 Windows/bin/Setup，运行时仅随应用安装，升级运行时需重新发布安装包。

在空目录运行 `dotnet 路径\TokenEyes.dll --preview` 可用模拟数据检查图表筛选，生成 dashboard.png、menu-light.png 和 menu-dark.png。运行 `TokenEyes.exe --smoke-test` 会短暂打开窗口，测试关闭到托盘及恢复主页后退出。
