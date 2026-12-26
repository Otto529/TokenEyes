<p align="center"><img src="docs/icon.png" width="128" alt="TokenEyes"></p>

<h1 align="center">TokenEyes</h1>

<p align="center">在菜单栏或系统托盘查看 AI 额度与重置时间，按项目、日期和模型统计本机 Token 用量。</p>

<p align="center">
  <a href="https://github.com/Otto529/TokenEyes/releases/latest">下载 macOS 版 / Windows 版</a> ·
  <a href="README.en.md">English</a>
</p>

## 主要功能

| 工具 | 可以查看的用量 |
| --- | --- |
| ChatGPT · Codex | 查看套餐、剩余额度百分比、重置倒计时和本机 Token 用量。 |
| Gemini · Antigravity | 查看 Gemini 会话用量。已登录且支持 `agy usage --json` 的 Antigravity CLI 还可提供额度和重置时间。 |
| Claude Code | 查看输入、输出和各模型用量，输入含缓存。订阅额度可在 Claude Code 中用 `/usage` 查看。 |
| 腾讯 WorkBuddy | 查看各模型的 Token 用量和消耗积分，以及最近会话的上下文占用和模型重置时间，以本机记录为准。 |

- **额度与重置倒计时**　随时看到额度窗口还剩多少、什么时候重置。额度显示为百分比，无法直接换算成剩余 Token 数。
- **多工具切换**　默认显示 ChatGPT，可以添加其他工具并在主窗口和菜单栏面板或托盘中切换。
- **按项目、日期和模型筛选**　选择项目，再切换近 7 天、近 30 天或全部记录。点击柱子查看当天各模型的用量，再点一次返回整个时段。
- **查看精确数字**　鼠标悬停在数字或柱子上查看明细。
- **自动刷新**　每 5 分钟自动刷新，也可以随时手动刷新。

| | macOS | Windows |
| --- | --- | --- |
| 运行方式 | 常驻菜单栏 | 常驻系统托盘 |
| 系统要求 | Apple 芯片 · macOS 26 及以上 | x64 · Windows 10 / 11 |
| 实时额度 | 使用 ChatGPT 桌面版内置的 Codex 命令行程序，可添加并切换多个 ChatGPT 账号 | 点击「指定 CLI」选择本机已登录的 `codex.exe` 或 `agy.exe` |
| 手动刷新 | ⌘R 刷新用量，⌘1 打开主窗口 | Ctrl+R 刷新用量 |

## 运行原理

TokenEyes 分为两部分。一个用 Rust 编写的共享核心负责读取和汇总各工具的本地记录，按本地日期、项目和模型统计输入、输出和总 Token 数。各平台的原生客户端负责界面展示，macOS 版使用 SwiftUI，Windows 版使用 WPF。两者通过同一套 C 接口（[tokeneyes.h](core/tokeneyes.h)）调用核心，因此统计逻辑在两个平台上完全一致。

| 工具 | 读取的本机数据 | 额度来源 |
| --- | --- | --- |
| ChatGPT · Codex | `~/.codex/` 下的会话记录 | Codex 命令行程序 |
| Gemini · Antigravity | `~/.gemini/` 下 Antigravity 的历史记录和会话日志 | Antigravity CLI（`agy usage --json`） |
| Claude Code | `~/.claude/projects/` 下的 JSONL 文件 | 不查询，请在 Claude Code 中使用 `/usage` |
| 腾讯 WorkBuddy | `~/.workbuddy/` 下的会话记录和数据库（只读） | 本机记录 |

默认情况下 TokenEyes 只读取本机文件，不上传任何会话内容。只有在查询实时额度时，才会运行本机安装的 Codex 命令行程序或 Antigravity CLI，由它们连接相应的服务。TokenEyes 没有独立的遥测后端。

[查看完整隐私说明 · 中文 / English](PRIVACY.md)
