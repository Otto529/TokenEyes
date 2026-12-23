<p align="center"><img src="docs/icon.png" width="96" alt="TokenEyes"></p>

# TokenEyes

[Download for macOS](https://github.com/Otto529/TokenEyes/releases/latest) · [简体中文](README.md) · [Build](docs/BUILD.md) · [Privacy](PRIVACY.md) · [Changelog](CHANGELOG.md)

TokenEyes shows local AI token usage in a native macOS window and menu bar panel. Pick a project and click a daily bar to see which models contributed to that day's total.

**v1.1.0 · Apple silicon · macOS 26 or later · Simplified Chinese interface · [MIT](LICENSE)**

## Install or upgrade

Quit any existing copy with ⌘Q. Download `TokenEyes-1.1.0-macOS-arm64.dmg` from [Releases](https://github.com/Otto529/TokenEyes/releases/latest), open it, drag TokenEyes into Applications and replace the previous copy. Launch it from Applications. The app is ad hoc signed and has not been notarized by Apple. macOS may block it. You can also [build from source](docs/BUILD.md). The prebuilt app needs no Rust installation. No Windows build is available yet.

## Choose a source

ChatGPT is selected by default. Use **添加+** to add a source.

| Source | Available information |
| --- | --- |
| ChatGPT · Codex | Plan, remaining quota percentages, reset times and local tokens. Install ChatGPT in Applications and sign in to Codex with a ChatGPT account. |
| Gemini · Antigravity | Gemini transcript counts. Quotas require a signed-in CLI that supports `agy usage --json`. |
| Claude · Claude Code | Local token usage including cached input. Use `/usage` in Claude Code for subscription limits. |
| Tencent · WorkBuddy | Tokens by model, credits consumed, latest session context usage and model reset time where recorded. |

Quota percentages cannot be converted directly to remaining tokens. Context usage is specific to a session. Codex filters sessions by account and user. Other sources can include several local accounts. Deleted logs, remote devices and incompatible log formats may leave gaps. TokenEyes does not report API billing.

## Explore usage and updates

- Choose 7 days, 30 days or all history. Hover over numbers or bars for exact values. Click a bar to narrow the model list to one day, then click again to clear it. Use the arrow keys to move between days.
- The main window and menu bar share filters and follow system appearance. Usage refreshes every five minutes. Press ⌘R to refresh or ⌘1 to open the main window.
- The app checks GitHub for stable releases daily by default. Open **设置** to disable or trigger checks. Green means no newer release was found. Red opens GitHub for a manual download. Gray means the status is unconfirmed. No update is downloaded or installed automatically.

See the [Rust core](core/), [Swift client](macOS/), [third-party notices](THIRD_PARTY_NOTICES.txt) and [contributing guide](CONTRIBUTING.md). Redact private information before opening an [issue](https://github.com/Otto529/TokenEyes/issues).
