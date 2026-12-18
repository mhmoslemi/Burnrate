<p align="center"><img src="docs/icon.png" width="160" alt="Burnrate icon"></p>

<h1 align="center">Burnrate</h1>

<p align="center"><b>See how fast you're burning through your Claude, Codex and Antigravity limits, right in your Mac's menu bar.</b></p>

[![CI](https://github.com/mhmoslemi/Burnrate/actions/workflows/build.yml/badge.svg)](https://github.com/mhmoslemi/Burnrate/actions/workflows/build.yml)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue)
![Swift](https://img.shields.io/badge/Swift-SwiftUI%20%2B%20WidgetKit-orange)
[![Release](https://img.shields.io/github/v/release/mhmoslemi/Burnrate)](https://github.com/mhmoslemi/Burnrate/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

Burnrate is a tiny native macOS app that shows how much of your **Claude** (Pro/Max), **Codex** (ChatGPT plan) and
**Antigravity** limits you've used and when they reset, so you never hit a wall in the middle of a task.

```
✳ 80%  ☁ 94%          ← menu bar: highest limit per tool
```

| Claude | Codex | Antigravity |
| --- | --- | --- |
| 5-hour session · Weekly · per-model weekly (e.g. **Fable**) | 5-hour · Weekly | Per-model quotas (5-hour · Weekly) |

## Features

- **Menu bar** – official Claude, Codex and Antigravity glyphs with the most-used limit of each; adapts to light and dark menu bars.
  Pick which tools appear there (⚙︎ → *Show in Menu Bar*); click it to see everything.
- **Popover** – every limit with a coloured bar (green < 70 %, orange < 90 %, red ≥ 90 %) and a reset countdown.
- **Widgets** – small (a ring per tool), medium (each tool's most-used limit) and large (every limit, with live
  countdowns) for the desktop and Notification Center.
- **No setup** – reuses the logins Claude Code, Codex and Antigravity already have on your Mac. No API keys to paste.
  Not signed in to Antigravity? There's a **Sign in** button.
- **Light** – ~600 lines of Swift, no dependencies, no background services besides the app itself.
- **Launch at login** – one toggle.

## Requirements

- macOS 14 Sonoma or later (Apple silicon or Intel)
- Xcode **Command Line Tools** (full Xcode is *not* needed): `xcode-select --install`
- For Claude: [Claude Code](https://claude.com/claude-code) signed in with a Claude subscription
- For Codex: the [Codex CLI](https://github.com/openai/codex) used at least once
- For Antigravity: the Antigravity CLI (`agy`) or its VS Code extension, running and signed in
- Optional: the Claude and ChatGPT desktop apps and the Antigravity VS Code extension. If they're installed, Burnrate
  copies the official logos from them when it starts; otherwise it shows letters instead.

## Install

### Download

Get `Burnrate-vX.Y.Z.zip` from the [latest release](https://github.com/mhmoslemi/Burnrate/releases/latest) (Apple silicon),
unzip it and move **Burnrate.app** to `/Applications`. The app isn't notarized by Apple, so clear the download
quarantine once before opening it:

```bash
xattr -dr com.apple.quarantine /Applications/Burnrate.app && open /Applications/Burnrate.app
```

### Build from source

```bash
git clone https://github.com/mhmoslemi/Burnrate.git
cd Burnrate
./build.sh --install
```

This builds the app from source, installs it to `/Applications/Burnrate.app` (or `~/Applications` if you can't write to
`/Applications`) and starts it. Because you build it
yourself, Gatekeeper doesn't block it and no Apple developer account is needed.

On first launch macOS may ask whether Burnrate (via `security`) can use the **"Claude Code-credentials"** Keychain
item. Click **Always Allow**, otherwise the Claude numbers can't load.

### Add the widget

Right-click the desktop → **Edit Widgets…** → search **Burnrate** → drag the small, medium or large "AI Usage" widget where
you want it. (Or open Notification Center → **Edit Widgets**.)

### Start at login

Click the menu bar item → turn on **Launch at login**.

### Update

```bash
cd Burnrate && git pull && ./build.sh --install
```

### Uninstall

```bash
pkill -x Burnrate; rm -rf /Applications/Burnrate.app ~/Applications/Burnrate.app ~/Library/Application\ Support/Burnrate
```

If you turned on Launch at login, turn it off in the menu first (or remove it in System Settings → General → Login Items).

## How it works

| | Source | Refresh |
| --- | --- | --- |
| **Claude** | `GET https://api.anthropic.com/api/oauth/usage`, the endpoint Claude Code's `/usage` command calls, authenticated with Claude Code's own OAuth token from the macOS Keychain (`security find-generic-password -s "Claude Code-credentials"`). | every 5 min |
| **Codex** | The newest `token_count` event in `~/.codex/sessions/**/rollout-*.jsonl`. Codex writes its current rate limits there after every turn, so no network call is needed. | every 60 s |
| **Antigravity** | The running `agy` hub on `127.0.0.1`, found through `~/.gemini/antigravity/daemon/hub_<port>.json` and asked for `RetrieveUserQuotaSummary` with the hub's local CSRF token. The hub holds the Google login; Burnrate never sees it. | every 60 s |

The app writes the combined result to `~/Library/Application Support/Burnrate/usage.json`. The widget is sandboxed
and only reads that file. It never touches the network or your credentials.

### Privacy & security

- The Claude token is read on demand and sent **only** to `api.anthropic.com`. It is never logged or written to disk.
- Codex logs are read locally; only the rate-limit numbers are kept.
- Antigravity is asked over loopback only (`127.0.0.1`); its sign-in runs Antigravity's own `agy login`.
- No analytics, no telemetry, no third-party servers.
- `~/Library/Application Support/Burnrate/claude-usage-raw.json` keeps the last raw usage answer (percentages and
  reset times only), which helps when Anthropic adds a new kind of limit.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| Claude shows *"Claude Code login not found"* | Run `claude` and sign in, then click **Refresh**. If macOS asked about the Keychain and you clicked *Deny*, quit and reopen Burnrate and choose **Always Allow**. |
| Claude shows *"login expired"* | Claude Code refreshes its token when you use it: run `claude` once, then **Refresh**. |
| Claude shows *"Rate limited – will retry"* | The usage endpoint throttles frequent reads; Burnrate keeps the last numbers and retries in 5 minutes. |
| Codex shows *"No Codex sessions yet"* | Run any Codex command once; it starts writing limits to `~/.codex/sessions`. |
| Widget not in the gallery | Make sure the app is in `/Applications` (or `~/Applications`) and has run once, then run `pluginkit -mAvvv -p com.apple.widgetkit-extension \| grep -i -A3 burnrate`. Log out and back in if it's listed but not shown. |
| Antigravity shows *"not running"* | Burnrate reads quota from a running `agy` hub: start `agy` or open VS Code with the Antigravity extension. |
| Antigravity shows *"not signed in"* | Click **Sign in to Antigravity…** in the popover (runs `agy login` in Terminal), then **Refresh**. |
| Letters instead of logos | Install the Claude / ChatGPT desktop apps or the Antigravity VS Code extension, then quit and reopen Burnrate. |

## Development

```bash
make            # build into build/Burnrate.app
make test       # unit tests (Swift Testing)
make install    # build, install and launch
make icon       # re-render the app icon
```

```
Sources/
  Shared/   Snapshot.swift (data model + usage.json), Logo.swift   ← compiled into app and widget
  App/      Providers.swift (Claude/Codex), Antigravity.swift, Logos.swift, BurnrateApp.swift (@main, menu bar UI)
  Widget/   UsageWidget.swift (WidgetKit)
Resources/  Info.plists, the widget's sandbox entitlements, AppIcon.icns
Tools/      make-icon.swift + make-icon.sh: render the app icon (Resources/AppIcon.icns, docs/icon.png)
Tests/      Swift Testing unit tests for the parsers (Package.swift exists only for `swift test`)
build.sh    swiftc + ad-hoc codesign, no Xcode project
```

Contributions are welcome: open an issue or a pull request. Please run `make test` before you send one, and keep the
app dependency-free. See [CONTRIBUTING.md](CONTRIBUTING.md).

## Disclaimer

Burnrate is an independent open-source project. It is **not affiliated with, endorsed by or sponsored by Anthropic,
OpenAI or Google**. Claude is a trademark of Anthropic; Codex and ChatGPT are trademarks of OpenAI; Antigravity is a
trademark of Google. The logos are not part of this repository or the app: Burnrate copies them at launch from the
vendors' own apps already installed on your Mac. The Claude usage
endpoint is not a public, documented API and may change without notice.

## License

[MIT](LICENSE)
