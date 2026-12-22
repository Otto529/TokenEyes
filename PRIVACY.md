# 数据与隐私

[返回首页](README.md) · [English summary](#english-summary)

## 应用会读取什么

| 位置 | 用途 |
| --- | --- |
| `~/.codex/auth.json` | 从本机登录信息中读取邮箱、账号和用户标识，用于显示账号和匹配会话。 |
| `~/.codex/sessions/` 与 `~/.codex/archived_sessions/` | 读取会话文件，使用会话 ID、工作目录、时间戳和 Token 计数计算项目及每日用量。 |
| `~/Library/Application Support/TokenEyes/Accounts/` | 为额外登录的账号分别创建目录，供 Codex 保存文件形式的登录凭据和运行数据。 |

会话文件可能包含对话正文和代码。应用会在本机读取这些文件进行统计。项目名称来自目录名，悬停时可能显示完整路径。切换到额外账号后，历史统计仍取自本机默认的 Codex 会话目录。

## 网络和账号

TokenEyes 通过 ChatGPT 桌面版内置的 Codex 命令行完成浏览器登录和额度查询。这些操作需要连接相关服务。TokenEyes 本身没有配置独立的遥测后端，也没有上传本地会话文件的功能。

账号凭据由 Codex 管理。退出或删除 TokenEyes.app 后，额外账号目录仍可能保留。处理登录数据前请确认目录对应的账号，避免误删默认 Codex 的凭据或会话。

## 反馈时如何保护信息

不要上传 `auth.json`、原始 JSONL、API Key、访问令牌或完整的账号目录。分享截图时遮盖邮箱、项目名称、路径和用量。构建自检会打印本机用量及套餐信息，提交日志前请先脱敏。

## English summary

TokenEyes reads local Codex authentication metadata and session files to match accounts and calculate usage. These files may contain credentials, prompts and code. Additional accounts use separate file-based Codex homes under Application Support. Removing the app may leave those directories in place.

Sign-in and quota checks use the Codex executable bundled with ChatGPT and require network access. Local session statistics are computed on the Mac. Never attach credentials, raw sessions or unredacted logs to a public report.
