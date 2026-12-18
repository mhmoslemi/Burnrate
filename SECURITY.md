# Security policy

## Supported versions

Only the latest release receives security fixes. If you build from source, update to the latest `main` or release
tag before reporting.

| Version        | Supported |
| -------------- | --------- |
| Latest release | Yes       |
| Older releases | No        |

## Reporting a vulnerability

Please **do not open a public issue**. Report it privately through GitHub's private vulnerability reporting:

**https://github.com/mhmoslemi/Burnrate/security/advisories/new**

Include what you found, how to reproduce it, the version or commit, your macOS version, and the impact you expect.
Please don't include real tokens or credentials; redact them.

We aim to acknowledge reports within 7 days and to keep you updated until the issue is resolved; complex fixes may
take longer. Once a fix is released we'll publish an
advisory and credit you, unless you'd rather stay anonymous. Please give us a reasonable chance to fix the issue
before disclosing it publicly.

## What Burnrate touches

Knowing what the app does with your data helps judge whether something is a vulnerability.

- **Claude**: reads Claude Code's OAuth token from the macOS Keychain item `Claude Code-credentials` by running
  `/usr/bin/security`. The token is sent only to `api.anthropic.com` over HTTPS to read usage. It is never logged
  or written to disk.
- **Codex**: reads Codex's session logs in `~/.codex/sessions` locally. Only the rate-limit numbers are kept. No
  network request is made.
- **Antigravity**: reads the local Antigravity hub's discovery file in `~/.gemini/antigravity/daemon` and asks that
  process for quota over loopback (`127.0.0.1`), using the hub's own local CSRF token. Burnrate never sees or
  handles the Google login.
- **Storage**: Burnrate never stores tokens. It writes only `usage.json` and `claude-usage-raw.json` to
  `~/Library/Application Support/Burnrate/`; both contain percentages and reset times only.
- **Widget**: runs in the App Sandbox with read-only access to that folder and no network access. It never touches
  credentials.
- No analytics, telemetry or third-party servers.

### In scope

- A token or credential being sent anywhere other than the hosts above, logged, or written to disk.
- Ways for another app or user to read or tamper with what Burnrate reads or writes.
- The widget gaining access beyond its read-only folder.
- Problems in `build.sh`, the Makefile or the GitHub workflows that could compromise a build or release.

### Out of scope

- Vulnerabilities in Claude Code, Codex, Antigravity or the vendors' APIs. Please report those to the vendors.
- Attacks that need an attacker who already controls your macOS user account.
