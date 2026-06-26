# Changelog

All notable changes to Homie are documented here.

## [0.1.0] — 2026-06-26

First release.

### Added
- **Edge-docked overlay** — a 22px strip of status dots pinned to the right screen
  edge; click to slide out the full translucent panel, which auto-collapses when the
  pointer leaves. Hover shows a subtle outline affordance.
- **Live session roster** sourced from Claude Code's session registry
  (`~/.claude/sessions/*.json`): accurate status (working / idle), PID, working
  directory, and automatic removal when a session closes.
- **Per-session detail** — project name, status with second-by-second timer
  ("working for 2m 13s" / "idle for 45s"), model chip, and token count from the
  transcript.
- **Finish notifications** — sound + auto-unfold + highlight of the exact session the
  moment it finishes its turn (`busy → idle`).
- **Window control** — click a row to raise that session's terminal/IDE window;
  **hide-all** minimizes every Claude-hosting window (via the Accessibility API).
- **Real usage limits** — live 5-hour session and 7-day weekly utilization from
  `api.anthropic.com/api/oauth/usage` (same data as `/usage`).
- **Settings** — notification sound on/off, system or custom sound (with Test),
  and panel background opacity; persisted across launches.
- **Brand** — green-dot-on-frosted-glass logo and app icon.
- **Installer** (`install.sh`) — builds, bundles, code-signs with a stable identity,
  installs to /Applications, and registers launch-at-login.

[0.1.0]: ./releases/Homie-v0.1.0.zip
