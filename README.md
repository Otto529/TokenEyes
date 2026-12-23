<p align="center"><img src="docs/icon.png" width="96" alt="TokenEyes"></p>

# TokenEyes

[下载 macOS 版](https://github.com/Otto529/TokenEyes/releases/latest) · [English](README.en.md)

在 Mac 菜单栏查看 AI 额度和重置时间，打开主窗口，按项目、日期和模型查看本机消耗的 Token。

## 主要功能

默认显示 ChatGPT。点击左侧「添加+」添加其他工具，之后可以在主窗口和菜单栏面板中切换。

| 工具 | 可以查看的用量 |
| --- | --- |
| ChatGPT · Codex | 切换账号，查看套餐、剩余额度百分比、重置倒计时和本机 Token 用量。 |
| Gemini · Antigravity | 查看 Gemini 会话用量。已登录且支持 `agy usage --json` 的 Antigravity CLI 还可提供额度和重置时间。 |
| Claude Code | 查看输入、输出和各模型用量，输入含缓存。订阅额度可在 Claude Code 中用 `/usage` 查看。 |
| 腾讯 WorkBuddy | 查看各模型的 Token 用量和消耗积分，以及最近会话的上下文占用和模型重置时间，以本机记录为准。 |

- **按项目和日期筛选**　选择项目，再切换近 7 天、近 30 天或全部记录。点击柱子查看当天各模型的用量，再点一次返回整个时段。
- **查看精确数字**　鼠标悬停在数字或柱子上查看明细。额度圆环显示剩余比例，无法直接换算成剩余 Token 数。
- **刷新用量**　每 5 分钟自动刷新。按 ⌘R 立即刷新，按 ⌘1 打开主窗口。

## macOS 本地启动

**Apple 芯片 · macOS 26 及以上**

### 直接安装

下载并打开上方链接中的 DMG，将 TokenEyes 拖入「应用程序」，再从那里启动。升级前按 ⌘Q 退出旧版。安装包使用临时签名，未经 Apple 公证，macOS 可能阻止打开。

查询 Codex 额度时，请将 ChatGPT 桌面版安装在「应用程序」中，并使用 ChatGPT 账号登录 Codex。

### 从源码启动

安装带 macOS 26 或更新 SDK 的 Xcode 或 Command Line Tools，以及稳定版 Rust 和 Cargo。下载并解压源码，在仓库根目录运行以下命令。首次运行需要联网获取依赖。

```sh
sh macOS/build.sh
open TokenEyes.app
```

## 隐私说明

会话记录在本机解析。登录和额度查询会连接相应服务。默认每天向 GitHub 检查一次版本，可在「设置」中关闭。检查请求不包含账号凭据、会话内容、项目路径或用量。

[查看完整隐私说明 · 中文 / English](PRIVACY.md)
