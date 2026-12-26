<p align="center"><img src="docs/icon.png" width="128" alt="TokenEyes"></p>

<h1 align="center">TokenEyes</h1>

<p align="center">Check AI quotas and reset times from the menu bar or system tray, and see how many tokens each project, day and model used on your machine.</p>

<p align="center">
  <a href="https://github.com/Otto529/TokenEyes/releases/latest">Download for macOS / Windows</a> ·
  <a href="README.md">简体中文</a>
</p>

## Features

| Tool | What you can see |
| --- | --- |
| ChatGPT · Codex | Check your plan, remaining quota percentage, reset countdown and local token usage. |
| Gemini · Antigravity | See token counts from Gemini sessions. A signed-in Antigravity CLI that supports `agy usage --json` can also provide quotas and reset times. |
| Claude Code | Review input, output and usage by model. Input includes cached tokens. For subscription limits, run `/usage` in Claude Code. |
| Tencent WorkBuddy | See tokens and credits used by model, the latest session's context usage and model reset time when available in local records. |

- **Quotas and reset countdowns.** See how much of each quota window is left and when it resets. Quotas are shown as a percentage, which cannot be converted directly into a token balance.
- **Multiple tools.** TokenEyes opens with ChatGPT selected. Add other tools and switch between them in the main window or from the menu bar panel or tray.
- **Filter by project, day and model.** Choose a project and the last 7 days, last 30 days or all history. Click a bar to see that day's model breakdown. Click again to return to the full period.
- **See exact counts.** Hover over a number or bar for details.
- **Automatic refresh.** TokenEyes refreshes every five minutes. You can also refresh by hand at any time.

| | macOS | Windows |
| --- | --- | --- |
| Runs in | The menu bar | The system tray |
| Requirements | Apple silicon · macOS 26 or later | x64 · Windows 10 / 11 |
| Live quotas | Uses the Codex command line tool bundled with the ChatGPT desktop app. You can add and switch between several ChatGPT accounts | Choose **指定 CLI** (Select CLI) to pick a signed-in `codex.exe` or `agy.exe` on your machine |
| Refresh by hand | ⌘R refreshes usage, ⌘1 opens the main window | Ctrl+R refreshes usage |

The app interface is currently available in Chinese only.

## How it works

TokenEyes has two parts. A shared core written in Rust reads and aggregates the local records of each tool and counts input, output and total tokens by local date, project and model. A native client on each platform draws the interface. The macOS app uses SwiftUI and the Windows app uses WPF. Both call the core through the same C interface defined in [tokeneyes.h](core/tokeneyes.h), so the statistics are identical on both platforms.

| Tool | Local data read | Quota source |
| --- | --- | --- |
| ChatGPT · Codex | Session records under `~/.codex/` | The Codex command line tool |
| Gemini · Antigravity | Antigravity history and session logs under `~/.gemini/` | Antigravity CLI (`agy usage --json`) |
| Claude Code | JSONL files in `~/.claude/projects/` | Not queried. Use `/usage` in Claude Code |
| Tencent WorkBuddy | Session records and a database under `~/.workbuddy/`, opened read-only | Local records |

By default TokenEyes only reads files on your machine and uploads no conversation content. Only when you check live quotas does it run the locally installed Codex command line tool or Antigravity CLI, and those tools contact the relevant providers. TokenEyes has no dedicated telemetry backend.

[Read the full privacy notice · English / 中文](PRIVACY.md#english)
