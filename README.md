<p align="center"><img src="docs/icon.png" width="96" alt="TokenEyes"></p>

# TokenEyes

[下载 macOS 版](https://github.com/Otto529/TokenEyes/releases/latest) · [English](README.en.md) · [构建指南](docs/BUILD.md) · [隐私说明](PRIVACY.md) · [更新记录](CHANGELOG.md)

TokenEyes 在 macOS 菜单栏和主窗口里展示 AI 工具的本机 Token 用量。选择一个项目，点击某天的柱子，就能看到那天用了哪些模型、每个模型消耗了多少 Token。

**v1.1.0 · Apple 芯片 · macOS 26 及以上 · 简体中文 · [MIT](LICENSE)**

## 安装或升级

1. 在 [GitHub Releases](https://github.com/Otto529/TokenEyes/releases/latest) 下载 `TokenEyes-1.1.0-macOS-arm64.dmg`。升级前按 ⌘Q 退出旧版。
2. 双击 DMG，将 TokenEyes 拖到右侧的「应用程序」。升级时选择替换。
3. 从「应用程序」启动。默认显示 ChatGPT，点击左侧「添加+」即可添加其他工具。使用预编译版无需安装 Rust。

安装包使用本地临时签名，未经过 Apple 公证，macOS 可能阻止打开。如果希望自己编译，请参考[构建指南](docs/BUILD.md)。当前没有 Windows 安装包。

## 支持的数据源

| 选择 | 可查看的数据 | 使用条件 |
| --- | --- | --- |
| ChatGPT · Codex | 套餐、额度剩余比例、重置时间和本机用量 | 将 ChatGPT 桌面版安装到「应用程序」，用 ChatGPT 账号登录 Codex |
| Gemini · Antigravity | 含 Gemini 计数的本地记录、可用的 5 小时及周额度 | 额度查询需要已登录且支持 `agy usage --json` 的 Antigravity CLI |
| Claude · Claude Code | 本机输入、输出、缓存和模型用量 | 需要本地 Claude Code 会话记录。订阅额度请在 Claude Code 中用 `/usage` 查看 |
| 腾讯 · WorkBuddy | 模型用量、消耗积分、最近会话上下文占用和模型重置时间 | 依赖本地日志和 SQLite 记录。缺少积分时显示「未知」 |

不同客户端版本可能使用不同的日志格式。Codex 按账号和用户标识筛选会话，其他来源可能合并多个本机账号。已删除的记录和其他设备上的用量不会自动补齐。应用不提供 API 账单查询。

## 看懂用量

- **圆环**显示账号额度剩余比例。大于 50% 为绿色，20% 到 50% 为黄色，低于 20% 为红色。剩余额度无法直接换算成剩余 Token 数。WorkBuddy 的上下文占用只代表最近会话。
- **项目与模型**按本机记录统计。选择近 7 天、近 30 天或全部，图下按用量列出模型。点击柱子聚焦当天，再点一次恢复整个时段。左右方向键可以切换有记录的日期。
- **数字与图表**支持悬停查看精确值。超过 100 万的数字使用 M 或 B 缩写。主窗口和菜单栏面板共享筛选条件，跟随系统深浅色外观。
- **账号与刷新**可通过邮箱菜单切换 Codex 账号。每 5 分钟刷新用量，也可按 ⌘R 手动刷新。⌘1 打开主窗口。

## 获取更新

默认每天向 GitHub 检查一次正式版，左下角「设置」可关闭或手动检查。绿点表示未发现更新，红点表示有新版本，灰点表示尚未确认。点击红点旁的提示打开 GitHub，手动下载并安装。TokenEyes 不会自动下载或替换应用。

## 开发与反馈

[共享 Rust 核心](core/) · [Swift 客户端](macOS/) · [贡献指南](CONTRIBUTING.md) · [第三方许可](THIRD_PARTY_NOTICES.txt)

在 [Issues](https://github.com/Otto529/TokenEyes/issues) 反馈时，请先隐藏邮箱、项目路径、用量及账号凭据。TokenEyes 是独立开源项目，与上述工具的提供方无隶属关系。
