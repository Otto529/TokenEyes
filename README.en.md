<p align="center"><img src="docs/icon.png" width="100" alt="TokenEyes"></p>

# TokenEyes

[简体中文](README.md) · [Build](docs/BUILD.md) · [Privacy](PRIVACY.md) · [Changelog](CHANGELOG.md)

TokenEyes shows the remaining Codex subscription allowance in the macOS menu bar. Open the main window to explore daily input and output tokens by project.

**Apple silicon · macOS 26 or later · Simplified Chinese interface · MIT**

## Install

1. Install the ChatGPT desktop app in Applications and sign in to Codex on this Mac with a ChatGPT account.
2. Download `TokenEyes-1.0-macOS-arm64.dmg` from this repository’s **Releases** section.
3. Open the disk image and drag TokenEyes into Applications. Quit any previous version with ⌘Q first.
4. Launch TokenEyes from Applications. Closing the main window leaves the menu bar panel available.

This build is ad hoc signed and has not been notarized by Apple. If macOS blocks it, review the source and [build it locally](docs/BUILD.md).

## Use the dashboard

- **Allowance.** The rings show remaining percentages and local reset times for the windows that Codex reports, typically five hours and one week. Green means above 50%, yellow means 20–50% inclusive, and red means below 20%.
- **Projects.** Select a working directory in the sidebar to filter token counts and the chart. Choose 用量概览 to see all projects. Allowance always applies to the account.
- **History.** Choose 7 days, 30 days, or all available history. Hover over a bar for the date, total, input and output. Click a bar and use the arrow keys to move between recorded days. Hover over M or B values for full counts.
- **Accounts.** Click the email address to add an account through Codex. Switching accounts changes the account queried by TokenEyes.
- **Controls.** Both views share filters and follow the system appearance. TokenEyes refreshes every five minutes. Press ⌘R to refresh or ⌘1 to show the main window.

## Data coverage

The quota response supplies percentages and reset times. It does not provide an exact remaining token balance. Local totals come from matching Codex session records, grouped by working directory and local date. Input includes cached input. Sessions on other devices, deleted records and records lacking matching identifiers may be absent.

This release supports Codex subscriptions on macOS. API billing, proxy balances and Windows are outside its scope. TokenEyes is an independent project unaffiliated with OpenAI.

See [Privacy](PRIVACY.md) before sharing diagnostics, [Contributing](CONTRIBUTING.md) to propose a change, and [LICENSE](LICENSE) for the MIT terms.
