# Contributing to Burnrate

Thanks for helping. Bug reports, fixes and new providers are all welcome. For anything bigger than a small fix,
please open an issue first so we can agree on the approach before you spend time on it.

Security issues: please don't open a public issue. See [SECURITY.md](SECURITY.md).

## Setup

- macOS 14 or later
- Xcode Command Line Tools (`xcode-select --install`). Full Xcode is not needed, and there is no Xcode project.

```bash
git clone https://github.com/mhmoslemi/Burnrate.git
cd Burnrate
make            # build build/Burnrate.app
make test       # run the unit tests (swift test)
make install    # build, install to /Applications and launch
make icon       # regenerate the app icon
make clean      # remove build output
```

To see the real app and widget, use `make install`; macOS only picks up widgets from an installed app.

## Project layout

```
Sources/
  Shared/   Snapshot.swift (data model + usage.json), Logo.swift   ← compiled into app and widget
  App/      Providers.swift (Claude/Codex), Antigravity.swift, BurnrateApp.swift (@main, Store + menu bar UI)
  Widget/   UsageWidget.swift (WidgetKit)
Tests/      unit tests (Swift Testing) and their fixtures
Resources/  Info.plists, the widget's sandbox entitlements, AppIcon.icns
Tools/      make-icon.swift + make-icon.sh: render the app icon
build.sh    swiftc + ad-hoc codesign, called by the Makefile
```

The app fetches usage and writes `~/Library/Application Support/Burnrate/usage.json`. The widget is sandboxed and only
reads that file.

## Adding a provider

A provider is two functions and a test. Use `Antigravity.swift` as a model.

1. **Parser**: a pure function from raw data to limits, e.g.
   `func parseFooLimits(data: Data, now: Date) -> [Limit]`. No I/O, so it can be tested with a fixture.
2. **Fetch**: `func fetchFoo(previous: [Limit]) async -> ProviderUsage`. It reads the file, process or endpoint, calls
   the parser and never throws: when data can't be read it returns a short user-facing `error`, keeping `previous`
   limits if they are still useful.
3. **Test**: a unit test in `Tests/` for the parser, backed by a real response trimmed to the fields you use.
   Remove every token, account or org ID, email address and anything else that identifies a person before you commit
   it.
4. **Wiring**: add the provider to `Store` in `BurnrateApp.swift`: a published property seeded from the saved
   snapshot, an entry in `all` (that sets the display order) and a call in `refresh`. The widget picks it up from
   `usage.json` automatically; add it to the widget's sample data so the gallery preview shows it.
5. **Docs**: add a row to the README's "How it works" table and note what the provider reads and where it sends it.

Credentials rules for providers: read them only when needed, send them only to the vendor's own host or to loopback,
and never log them or write them to disk.

## Code style

- Follow the [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/).
- Four-space indentation (see `.editorconfig`).
- Keep diffs small and focused: one change per pull request, no drive-by reformatting.
- No dependencies: no Swift packages and nothing beyond what ships with macOS and the Command Line Tools.
- Comment the *why* when the code can't show it; skip comments that repeat the code.

## Commit messages

- Subject in the imperative mood, at most 72 characters: `Add Antigravity provider`, not `Added…` or `Adds…`.
- A blank line, then a body explaining **why** the change is needed. The diff already shows what changed.

```
Keep last Claude numbers when the usage endpoint rate-limits

The endpoint returns 429 when polled often. Showing an error replaced
good data with nothing, so keep the previous limits and retry later.
```

## Pull requests

1. Fork the repo and create a branch from `main`.
2. Make your change, with a test if it touches parsing or other logic.
3. Run `make test` and, for UI or data changes, check the menu bar, popover and widget after `make install`.
4. Add a line to `CHANGELOG.md` under `## [Unreleased]`.
5. Open the pull request and fill in the template. CI builds the app and runs the tests; it must pass before merge.

A maintainer will review it. Expect questions and requests for small changes; that's normal.

## Releases

For maintainers:

1. In `CHANGELOG.md`, rename `## [Unreleased]` to `## [X.Y.Z] - YYYY-MM-DD`, start a new empty `Unreleased`
   section above it and add the link reference at the bottom.
2. Set `CFBundleShortVersionString` in `Resources/App-Info.plist` and `Resources/Widget-Info.plist` to `X.Y.Z`.
3. Commit (`Release vX.Y.Z`), then tag and push:

   ```bash
   git tag vX.Y.Z
   git push origin main vX.Y.Z
   ```

4. The release workflow builds the app and attaches the zip to the GitHub release for that tag. Check that the
   release notes match the changelog.

Versions follow [Semantic Versioning](https://semver.org/).

## Code of conduct

Everyone taking part is expected to follow the [Code of Conduct](CODE_OF_CONDUCT.md).
