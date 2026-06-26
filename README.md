<div align="center">

<img src="assets/logo.png" width="120" alt="Homie logo" />

# HOMIE

**Edge-of-screen monitor for Claude Code agents on macOS. Watches every running session, pings you the moment one finishes, and shows your real usage limits — all from a near-invisible strip.**

![Release](https://img.shields.io/badge/release-v0.1.0-2ea44f)
![macOS](https://img.shields.io/badge/macOS-14.0%2B-blue)
![Signed](https://img.shields.io/badge/code--signed-Apple%20Development-lightgrey)
![Swift](https://img.shields.io/badge/Swift-6-orange)

**[⬇ Download](releases/Homie-v0.1.0.zip)** · **[Build from source](#build-from-source)** · **[How it works](#how-it-works)** · **[Changelog](CHANGELOG.md)**

<br/>

<img src="assets/expanded.png" width="320" alt="Homie expanded panel" />

</div>

## Features

- 🟢 **Edge-docked & out of the way** — folds to a 22px strip of status dots pinned to the screen edge; click the dots to reveal the full panel, which auto-collapses when you move away.
- 🔔 **Finish notifications** — a sound + auto-unfold the instant a session finishes its turn, with the **exact session highlighted** so you know which one needs you.
- ⏱ **Live status** — per-session state (working / idle), with second-by-second timers ("working for 2m 13s", "idle for 45s").
- 🪟 **One-click window control** — click a row to bring that session's terminal/IDE window to the front; **hide-all** minimizes every Claude window at once.
- 📊 **Real usage limits** — shows your actual **5-hour session** and **7-day weekly** utilization (the same numbers as `/usage`), pulled live from the API.
- 🎨 **Customizable** — pick the notification sound (or a custom file, or off) and tune the panel's glass transparency.
- 🪶 **Native & light** — a single Swift/AppKit menu-bar app, floats above full-screen apps, never steals focus.

## Screenshots

| Folded (idle) | Expanded | Settings |
|:---:|:---:|:---:|
| <img src="assets/folded.png" width="60" /> | <img src="assets/expanded.png" width="260" /> | <img src="assets/settings.png" width="260" /> |
| Dots peek from the edge | Status, timers, usage | Sound & appearance |

## How it works

Homie reads everything **locally** — no scraping, no terminal hooks required:

| Signal | Source |
|---|---|
| Roster, status, PID, removal | `~/.claude/sessions/*.json` (the live session registry Claude Code maintains) |
| Tokens & model | `~/.claude/projects/**/*.jsonl` transcripts (tailed incrementally) |
| Usage limits | `api.anthropic.com/api/oauth/usage` via your Keychain OAuth token |
| Window raise / minimize | macOS Accessibility API, matched to the project window |

Status comes straight from the session registry (`busy` → working, `idle` → finished),
so it's accurate and a closed session disappears the moment it ends.

## Download

Grab the latest signed build:

### [⬇ Homie-v0.1.0.zip](releases/Homie-v0.1.0.zip)  ·  macOS 14+

1. Unzip and move **Homie.app** to `/Applications`.
2. First launch: **right-click → Open** (it's code-signed with a development cert, not yet notarized, so Gatekeeper asks once).
3. Grant Accessibility — see below.

All builds live in [`releases/`](releases); see the [full changelog](CHANGELOG.md).

## Build from source

```bash
bash install.sh
```

`install.sh` builds a release binary, bundles `Homie.app` (with icon), code-signs it with a
stable identity, installs to **/Applications**, and registers **launch-at-login**.

Or just run it in place:

```bash
swift run -c release
```

> **Requirements:** macOS 14+, Xcode / Swift 6 toolchain.

### Grant Accessibility (one time)

To raise/minimize specific windows, enable Homie under
**System Settings → Privacy & Security → Accessibility**. Because Homie is signed with a
stable identity, this permission persists across updates.

## Settings

Open with the ⚙️ button in the panel header:

- **Notification sound** — on/off, choose a system sound, or pick a custom audio file (with a Test button).
- **Panel background opacity** — how transparent the unfolded glass panel is.

## Status colors

| Color | Meaning |
|---|---|
| 🟢 Green (pulsing) | Working |
| 🟠 Orange | Idle / finished — waiting for you |
| 🟡 Yellow | Waiting for input |

## Tech

Swift 6 · SwiftUI + AppKit · `NSPanel` overlay · Accessibility API · zero runtime dependencies.

---

<div align="center">

Thanks for using this tool — feel free to **fork it** and open some **pull requests**.

<sub>Built for people running more Claude agents than they can watch.</sub>

Done by **Glebs Maksimovs**

</div>
