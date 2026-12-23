<p align="center"><img src="docs/icon.png" width="96" alt="TokenEyes"></p>

# TokenEyes

[Download for macOS](https://github.com/Otto529/TokenEyes/releases/latest) · [简体中文](README.md)

Check AI quotas and reset times in the Mac menu bar. Open the main window to see how many tokens each project and model used on a given day.

## Features

TokenEyes opens with ChatGPT selected. Choose **添加+** in the sidebar to add another tool. You can then switch tools in the main window or menu bar panel.

| Tool | What you can see |
| --- | --- |
| ChatGPT · Codex | Switch accounts and check your plan, remaining quota percentage, reset countdown and local token usage. |
| Gemini · Antigravity | See token counts from Gemini sessions. A signed-in Antigravity CLI that supports `agy usage --json` can also provide quotas and reset times. |
| Claude Code | Review input, output and usage by model. Input includes cached tokens. For subscription limits, run `/usage` in Claude Code. |
| Tencent WorkBuddy | See tokens and credits used by model, the latest session’s context usage and model reset time when available in local records. |

- **Filter by project and day.** Choose a project and the last 7 days, last 30 days or all history. Click a bar to see that day’s model breakdown. Click again to return to the full period.
- **See exact counts.** Hover over a number or bar for details. Quota rings show the percentage remaining, which cannot be converted directly into a token balance.
- **Refresh usage.** TokenEyes refreshes every five minutes. Press ⌘R to refresh now or ⌘1 to open the main window.

## Run on macOS

**Apple silicon · macOS 26 or later**

### Install the app

Download the DMG from the link above. Open it, drag TokenEyes into Applications and launch it there. Quit the previous version with ⌘Q before upgrading. The app is ad hoc signed and has not been notarized by Apple. macOS may block it.

To check Codex quotas, install the ChatGPT desktop app in Applications and sign in to Codex with your ChatGPT account.

### Run from source

Install Xcode or Command Line Tools with the macOS 26 SDK or later, plus stable Rust and Cargo. Download and extract the source, then run these commands from the repository root. The first build downloads dependencies.

```sh
sh macOS/build.sh
open TokenEyes.app
```

## Privacy

TokenEyes processes session logs locally. Sign-in and quota requests contact the relevant providers. By default, the app checks GitHub for updates daily. You can disable this in **设置**. The check sends no account credentials, conversation content, project paths or usage data.

[Read the full privacy notice · English / 中文](PRIVACY.md#english)
