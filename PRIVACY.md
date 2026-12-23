# 数据与隐私

[返回首页](README.md) · [English summary](#english-summary)

## 本地读取

| 数据源 | 位置和用途 |
| --- | --- |
| Codex | 从 `~/.codex/auth.json` 取得邮箱和账号、用户标识，匹配 `~/.codex/sessions/` 与 `archived_sessions/` 的会话。额外账号由 Codex 在 `~/Library/Application Support/TokenEyes/Accounts/` 的独立目录保存登录凭据和运行数据。 |
| Antigravity | 读取 `~/.gemini/` 下 antigravity、antigravity-ide 和 antigravity-cli 的历史与会话日志，匹配项目及 Gemini 用量。 |
| Claude Code | 读取 `~/.claude/projects/` 下的 JSONL，按消息标识去重并汇总输入、缓存和输出。 |
| WorkBuddy | 读取 `~/.workbuddy/projects/` 下的 JSONL，只读查询 `~/.workbuddy/workbuddy.db` 中的上下文和积分数据。 |

日志可能包含对话正文和代码。TokenEyes 在本机解析记录，界面显示账号、项目路径、模型、用量和时间等信息。Codex 以外的来源可能包含多个本机账号的记录。切换 Codex 账号不会改变其他客户端的登录。删除应用不会自动删除额外账号目录。

## 网络访问

- Codex 登录和额度查询通过本机 Codex 命令行连接相关服务。Gemini 额度查询通过本机 Antigravity CLI 执行。
- 默认每天请求 GitHub 公开仓库 Otto529/TokenEyes 的最新正式版本标签。可在左下角「设置」关闭自动检查，也可以手动检查。GitHub 能看到常规网络请求信息，例如 IP 地址和 User-Agent。请求不附带账号凭据、项目路径、Token 用量或会话正文。
- 本机偏好设置保存已添加的数据源、当前选择、自动检查开关、上次成功检查时间和版本标签。点击更新链接后由浏览器打开 GitHub。应用不会自动下载或安装更新。
- TokenEyes 没有独立的遥测后端，也不会上传原始会话文件。

## 反馈前请脱敏

请勿提交登录文件、API Key、令牌、原始会话或数据库。截图中请遮盖邮箱、项目名称、路径和用量。自检输出包含真实统计及套餐信息，分享前请检查。

## English summary

TokenEyes parses local logs for Codex, Gemini in Antigravity, Claude Code and WorkBuddy. It reads WorkBuddy's SQLite database in read-only mode. Logs may contain messages or code. Codex sessions are matched to account and user IDs. Other sources may include multiple local accounts. Extra Codex profiles can persist after uninstall.

Codex and Antigravity CLI requests may contact their providers. The optional daily GitHub check requests the latest public release tag without attaching user accounts, prompts, project paths or usage data. GitHub receives ordinary network metadata. Downloads are manual. No independent telemetry backend is configured. Never post raw logs, credentials or unredacted diagnostics.
