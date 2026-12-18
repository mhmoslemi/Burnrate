<p align="center">
  <img src="docs/icon.png?v=1.1.0" width="128" alt="Burnrate icon">
</p>

<h1 align="center">Burnrate</h1>

<p align="center">
  <b>Your AI limits, at a glance.</b><br>
  Claude, Codex and Antigravity usage in your Mac's menu bar and widgets, so you see the wall before you hit it.
</p>

<p align="center">
  <a href="https://github.com/mhmoslemi/Burnrate/releases/latest"><img src="https://img.shields.io/github/v/release/mhmoslemi/Burnrate?label=download&color=f26b38" alt="Download"></a>
  <a href="https://github.com/mhmoslemi/Burnrate/actions/workflows/build.yml"><img src="https://github.com/mhmoslemi/Burnrate/actions/workflows/build.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-111?logo=apple" alt="macOS 14+">
  <img src="https://img.shields.io/badge/SwiftUI-WidgetKit-orange?logo=swift&logoColor=white" alt="SwiftUI + WidgetKit">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-3c9" alt="MIT license"></a>
</p>

<p align="center">
  <a href="#install"><b>Install</b></a> ·
  <a href="#features"><b>Features</b></a> ·
  <a href="#how-it-works"><b>How it works</b></a> ·
  <a href="#privacy"><b>Privacy</b></a> ·
  <a href="#faq"><b>FAQ</b></a>
</p>

<p align="center">
  <img src="docs/hero.png?v=1.1.0" alt="Burnrate's menu bar item, popover and widgets showing Claude, Codex and Antigravity usage">
</p>

---

You're three files into a refactor when the message lands: *usage limit reached, resets at 9 PM.*
**Burnrate** keeps every 5-hour and weekly window of the AI coding tools you pay for one glance away, with a
countdown to each reset, so you can pace yourself or switch tools *before* you get cut off.

## Features

- 🔥 **Menu bar at a glance.** The official Claude, Codex and Antigravity marks with each tool's most-used limit.
  It's a template image, so it tints like a native icon on light and dark menu bars. Choose which tools show there
  (⚙︎ → *Show in Menu Bar*); click it for everything else.
- 📊 **Every limit, not just one.** Claude's 5-hour session, weekly and per-model weekly limits (like **Fable**);
  Codex's 5-hour and weekly windows; Antigravity's per-model quotas. Each gets a bar that turns green → orange → red
  and a live "resets in 2h 11m" countdown.
- 🔥 **Your actual burn rate.** For every limit Burnrate projects where your current pace lands at reset:
  *On pace · ~75% by reset*, or a heads-up like ***Limit in ~1d 0h at this pace*** while there's still time to slow down.
- 📈 **History.** Tokens per hour for the last 24 hours and per day for the last 7 and 30 days, stacked by tool, with
  averages and peaks. Read straight from Claude Code's and Codex's local logs, incrementally, in the background.
- 🧩 **Two widgets, three sizes each.** *AI Usage* (rings, a one-row summary, or every limit with burn-rate warnings)
  and *Usage History* (today, the week, the last 24 hours), on the desktop or in Notification Center.
- 🔑 **Zero setup.** Reuses the sign-ins Claude Code, Codex and Antigravity already have on your Mac. No API keys,
  no accounts, no copy-pasting tokens. Antigravity not signed in? There's a button for that.
- 🪶 **Featherweight.** ~740 lines of Swift, zero dependencies, ~37 MB of memory and practically 0% CPU: it skips
  work when nothing changed and only redraws when a number moves.
- 🔒 **Private by design.** No analytics, no servers of ours. Your credentials never leave the tools that own them.

<p align="center">
  <img src="docs/widgets.png?v=1.1.0" alt="AI Usage widgets: small rings, medium summary and large detail" width="820">
</p>

<p align="center">
  <img src="docs/history.png?v=1.1.0" alt="Usage History widgets: today, the last 7 days and the last 24 hours, stacked by tool" width="820">
</p>

## Supported tools

| Tool | Limits shown | Where the numbers come from |
| --- | --- | --- |
| <img src="https://img.shields.io/badge/-Claude-d97757" alt=""> **Claude** (Pro / Max) | 5-hour session · Weekly · Per-model weekly (e.g. Fable) | The same endpoint Claude Code's `/usage` uses |
| <img src="https://img.shields.io/badge/-Codex-5b5bd6" alt=""> **Codex** (ChatGPT plans) | 5-hour · Weekly | Codex's own local session logs |
| <img src="https://img.shields.io/badge/-Antigravity-4285f4" alt=""> **Antigravity** | Per-model quotas (5-hour · Weekly) | The local `agy` hub on your Mac |

## Install

### Download

1. Grab **`Burnrate-vX.Y.Z.dmg`** from the [latest release](https://github.com/mhmoslemi/Burnrate/releases/latest)
   (Apple silicon, macOS 14 or later). A `.zip` is there too.
2. Open it and drag **Burnrate** onto **Applications**.
3. Burnrate isn't notarized by Apple yet, so clear the download quarantine once and open it:

   ```bash
   xattr -dr com.apple.quarantine /Applications/Burnrate.app && open /Applications/Burnrate.app
   ```

### Build from source

All you need is the Xcode **Command Line Tools** (`xcode-select --install`). Full Xcode isn't required.

```bash
git clone https://github.com/mhmoslemi/Burnrate.git
cd Burnrate
make install
```

That builds the app, installs it to `/Applications` (or `~/Applications` without admin rights) and starts it. A build
you made yourself is never blocked by Gatekeeper, and no Apple developer account is needed.

### First run

- **Keychain prompt.** macOS may ask whether Burnrate (via `security`) can read the **"Claude Code-credentials"**
  Keychain item. Choose **Always Allow**; that's how it reads your Claude usage.
- **Widgets.** Right-click the desktop → **Edit Widgets…** → search **Burnrate** → drag in the small, medium or large
  *AI Usage* widget.
- **Start at login.** Click the menu bar item → ⚙︎ → **Launch at Login**.

### Update · Uninstall

```bash
cd Burnrate && git pull && make install
```

```bash
pkill -x Burnrate; rm -rf /Applications/Burnrate.app ~/Applications/Burnrate.app ~/Library/Application\ Support/Burnrate
```

If you turned on Launch at Login, turn it off first (or in System Settings → General → Login Items).

### Requirements

| For | You need |
| --- | --- |
| The app | macOS 14 Sonoma or later |
| Claude | [Claude Code](https://claude.com/claude-code), signed in with a Claude subscription |
| Codex | The [Codex CLI](https://github.com/openai/codex), used at least once |
| Antigravity | The Antigravity CLI (`agy`) or its VS Code extension, running and signed in |
| Full Codex history *(optional)* | [`zstd`](https://github.com/facebook/zstd) (`brew install zstd`). Codex compresses logs older than about a week; with `zstd` installed Burnrate reads them too, so the 30-day chart is complete. |
| Logos *(optional)* | The Claude / ChatGPT desktop apps and the Antigravity VS Code extension. Burnrate copies each vendor's logo from them at launch; otherwise it shows a letter. |

## How it works

| | Source | Refresh |
| --- | --- | --- |
| **Claude** | `GET https://api.anthropic.com/api/oauth/usage`, the endpoint Claude Code's `/usage` command calls, authenticated with Claude Code's own OAuth token from the macOS Keychain. | 5 min |
| **Codex** | The newest `token_count` event in `~/.codex/sessions/**/rollout-*.jsonl`. Codex writes its rate limits there after every turn, so no network call is needed. If the log hasn't changed, nothing is read. | 1 min |
| **Antigravity** | The running `agy` hub on `127.0.0.1`, found through `~/.gemini/antigravity/daemon/hub_<port>.json` and asked for `RetrieveUserQuotaSummary` with the hub's local CSRF token. | 1 min |

**History** comes from the same local logs: every Claude Code reply (`~/.claude/projects/**/*.jsonl`) and every Codex
turn (`~/.codex/sessions`, including archived and zstd-compressed logs) is counted once, by hour. Burnrate remembers
how far it has read each file, so after the first pass (well under a second on a month of heavy use) a refresh only
reads what's new. Charts count fresh input + output tokens; cached input is shown separately because it's nearly free.
Antigravity keeps no local token log, so it has limits and burn rate but no history.

**Burn rate** is a straight-line projection: how much of the window has passed versus how much of the limit you've
used. It stays quiet until at least 5% of the window (15 minutes minimum) has elapsed.

The app writes its results to `~/Library/Application Support/Burnrate/` (`usage.json`, `stats.json`). The widgets are
sandboxed, have no network access and only read that one folder.

## Privacy

- **Your Claude token** is read from the Keychain on demand and sent **only** to `api.anthropic.com`. It is never
  logged or written to disk.
- **Codex logs** are read locally; only the rate-limit numbers are kept.
- **Antigravity** is asked over loopback (`127.0.0.1`) only. The hub holds your Google login; Burnrate never sees it,
  and *Sign in* simply runs Antigravity's own `agy login`.
- **No analytics, no telemetry, no third-party servers.** See [SECURITY.md](SECURITY.md) for the full threat model
  and how to report a vulnerability.

## FAQ

**Does checking usage use up my limits?**
No. Burnrate reads usage counters and local logs; it never sends a prompt to any model.

**Will it slow my Mac down?**
No. It uses about 40 MB of memory and is idle between refreshes. Log reading runs at background priority, reads only
new bytes, and skips files that haven't changed.

**Why do my History totals differ from my bill?**
History counts what Claude Code and Codex log on this Mac. Usage from other devices or from the Claude / ChatGPT apps
isn't in those logs (it still counts toward the limits Burnrate shows).

**Why does it need my Keychain?**
Claude's limits are only available from Anthropic's usage endpoint, which needs the sign-in Claude Code already
stored. Burnrate borrows it read-only; it can't change or export it.

**Something shows an error. What now?**

| Message | Fix |
| --- | --- |
| *Claude Code login not found* | Run `claude` and sign in, then **Refresh**. If you denied the Keychain prompt, reopen Burnrate and choose **Always Allow**. |
| *Claude login expired* | Claude Code refreshes its token when you use it: run `claude` once, then **Refresh**. |
| *Rate limited – will retry* | The usage endpoint throttles frequent reads; Burnrate keeps the last numbers and tries again in 5 minutes. |
| *No Codex sessions yet* | Run any Codex command once. |
| *Antigravity not running* | Start `agy`, or open VS Code with the Antigravity extension. |
| *Antigravity: not signed in* | Click **Sign in to Antigravity…** in the popover, finish in Terminal, then **Refresh**. |
| Widget missing from the gallery | Run `make install` again (it re-registers the widget), or run `pluginkit -e use -i io.github.mhmoslemi.Burnrate.Widget`. Copies of Burnrate in the Trash or on a mounted DMG can confuse macOS: empty the Trash / eject the DMG. |
| Codex history stops about a week back | Install `zstd` (`brew install zstd`) so Burnrate can read Codex's compressed logs. |
| Letters instead of logos | Install the vendor's app (see Requirements), then quit and reopen Burnrate. |

## Development

```bash
make            # build build/Burnrate.app
make test       # unit tests (Swift Testing)
make install    # build, install and launch
make dmg        # package build/Burnrate.dmg (drag-to-Applications disk image)
make icon       # re-render the app icon
Tools/make-screenshots.sh   # re-render the README images from the real views
```

```
Sources/
  Shared/   ← compiled into the app and both widgets
            Snapshot.swift (limits model), Stats.swift (history model), Pace.swift (burn rate),
            HistoryChart.swift (charts), Logo.swift (logos, shared views)
  App/      Providers.swift (Claude, Codex limits), Antigravity.swift, LogScanner.swift (incremental log reader),
            ClaudeHistory.swift, CodexHistory.swift, StatsView.swift, Logos.swift, BurnrateApp.swift (@main, menu bar)
  Widget/   UsageWidget.swift (AI Usage), HistoryWidget.swift (Usage History)
Tests/      Swift Testing suites for every parser, the scanner, history and burn rate
Resources/  Info.plists, the widget's sandbox entitlements, AppIcon.icns
Tools/      App icon, README image and DMG builders
build.sh    swiftc + ad-hoc codesign: no Xcode project
```

Contributions are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md), run `make test`, and keep it dependency-free.
Every push runs the tests, builds on the oldest and newest macOS runners, and lints the scripts. Every `vX.Y.Z` tag
publishes a release.

## Disclaimer

Burnrate is an independent open-source project, **not affiliated with, endorsed by or sponsored by Anthropic, OpenAI
or Google**. Claude is a trademark of Anthropic; Codex and ChatGPT are trademarks of OpenAI; Antigravity is a
trademark of Google. The app doesn't ship these logos: it copies them at launch from the vendors' own apps on your
Mac, and the screenshots show them as they appear there. The Claude usage endpoint isn't a public, documented API and
may change without notice.

## License

[MIT](LICENSE) © mhmoslemi
