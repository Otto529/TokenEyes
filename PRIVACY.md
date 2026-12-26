# 隐私说明 / Privacy

[中文](#中文) · [English](#english)

## 中文

### Windows v1.2.0

Windows 版在本机读取登录信息和会话记录，使用日志中的额度快照，不发起在线额度查询。设置及按邮箱哈希区分的 Pro 显示倍数保存在 `%LOCALAPPDATA%\TokenEyes`，卸载后保留。默认每天向 GitHub 检查正式版本，可在设置中关闭。检查请求不包含邮箱、日志和用量。详见 [Windows 说明](Windows/README.md)。

### 本机数据

TokenEyes 在 Mac 上读取并解析所选工具的记录。会话文件可能包含对话和代码。应用使用其中的时间、工作目录、模型和用量数据生成统计，不会上传原始会话文件。

| 来源 | 读取或保存的数据 |
| --- | --- |
| Codex | 从 `~/.codex/auth.json` 读取邮箱、账号和用户标识，匹配 `~/.codex/sessions/` 和 `~/.codex/archived_sessions/` 中的会话。 |
| Antigravity | 读取 `~/.gemini/` 下 `antigravity`、`antigravity-ide` 和 `antigravity-cli` 的历史记录和会话日志，匹配项目与 Gemini 用量。 |
| Claude Code | 读取 `~/.claude/projects/` 下的 JSONL 文件，按消息标识去重，统计输入、缓存和输出。 |
| WorkBuddy | 从 `~/.workbuddy/projects/` 读取会话记录，以只读方式查询 `~/.workbuddy/workbuddy.db` 中的积分和上下文数据。 |

Codex 按账号和用户标识区分会话。其他工具的统计可能包含多个本机账号。切换 TokenEyes 中的 Codex 账号不会改变其他客户端的登录。额外账号的凭据和运行数据由 Codex 保存在 `~/Library/Application Support/TokenEyes/Accounts/`，删除应用后该目录可能仍然存在。

应用在本机偏好设置中保存已添加和当前选中的工具、自动检查更新开关、上次成功检查时间和版本标签。

### 网络访问

- Codex 登录和额度查询通过本机 Codex 命令行连接相关服务。Gemini 额度查询通过 Antigravity CLI 完成。
- 默认每天向 GitHub 查询一次 `Otto529/TokenEyes` 的最新正式版。可在「设置」中关闭自动检查或手动检查。GitHub 可见 IP 地址和 User-Agent 等常规请求信息。请求不包含账号凭据、会话正文、项目路径或 Token 用量。
- 点击更新提示后，默认浏览器会打开 GitHub。应用不会自动下载或安装更新，也没有独立的遥测后端。

### 分享截图与日志

请遮盖邮箱、项目名、路径、套餐和用量。自检结果也可能包含这些信息。请勿公开登录文件、API 密钥、访问令牌、原始会话或数据库。

## English

### Windows v1.2.0

Windows reads local account and usage records. Quotas come from local snapshots. Settings and optional Pro display preferences keyed by email hash remain in the local TokenEyes settings folder after uninstall. Daily GitHub update checks can be disabled and do not include email, logs or usage.

### Data on your Mac

TokenEyes reads and processes records from the selected tool on your Mac. Session files may contain conversations and code. TokenEyes uses timestamps, working directories, model names and usage counts to generate statistics. It does not upload raw session files.

| Source | Data read or stored |
| --- | --- |
| Codex | Reads the email address, account ID and user ID from `~/.codex/auth.json` to match sessions in `~/.codex/sessions/` and `~/.codex/archived_sessions/`. |
| Antigravity | Reads history and transcripts from `antigravity`, `antigravity-ide` and `antigravity-cli` under `~/.gemini/` to associate Gemini usage with projects. |
| Claude Code | Reads JSONL files in `~/.claude/projects/`, removes duplicates by message ID and counts input, cache and output tokens. |
| WorkBuddy | Reads sessions in `~/.workbuddy/projects/` and opens `~/.workbuddy/workbuddy.db` in read-only mode for credits and context usage. |

Codex sessions are matched by account and user ID. Other tools may combine records from multiple local accounts. Switching Codex accounts in TokenEyes does not change the sign-in state of other clients. Codex stores credentials and runtime data for additional accounts in `~/Library/Application Support/TokenEyes/Accounts/`. This directory may remain after uninstalling the app.

Local preferences store the tools you added, your current selection, the automatic update check setting, the time of the last successful check and the release tag.

### Network access

- The local Codex CLI contacts its service for sign-in and quota requests. Gemini quota requests use the Antigravity CLI.
- By default, TokenEyes asks GitHub for the latest stable release of `Otto529/TokenEyes` once a day. In **设置**, you can turn off automatic checks or check manually. GitHub receives standard request metadata such as your IP address and User-Agent. The request contains no account credentials, conversation content, project paths or token usage.
- Clicking an update notification opens GitHub in your default browser. TokenEyes does not automatically download or install updates. It has no dedicated telemetry backend.

### Sharing screenshots and logs

Hide email addresses, project names, paths, plans and usage figures. Diagnostic output may contain the same information. Never publish authentication files, API keys, access tokens, raw transcripts or databases.
