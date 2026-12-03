# Changelog

All notable changes to this project are documented here. Format loosely
follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versions are
`0.x` until the interface settles.

## [Unreleased]

### Added

- Password saving is back, keyring only: `--save-password` stores the NTNU
  password in the macOS Keychain or via libsecret (`secret-tool`) and
  refuses when neither exists; the plain-text fallback is gone.
  `TBANE_KEYRING` forces a backend.
- The askpass helper answers only password prompts. One-time codes and other
  prompts are asked on the terminal, and a rejected password is not retried,
  so 2FA keeps working and a stale password cannot lock the account. The
  runtime copy is deleted on first use.

### Fixed

- Connecting no longer hangs for two minutes on networks with broken IPv6:
  ssh uses IPv4, a connect timeout and keepalives (ssh runs as root, so
  `~/.ssh/config` does not apply).
- `--status` deleted the pidfile of a live tunnel, and reported UP while
  still connecting (now CONNECTING, exit 2).
- GUI: spinner and buttons follow the operation in progress; closing the
  window before the tunnel is up no longer crashes the notification.

### Changed

- The CLI asks for the NTNU username on first run instead of assuming the
  computer username.
- New app and symbolic icons following the GNOME HIG: a metro train in a
  tunnel portal, replacing the roundel tile. The window shows the portal
  with the train when connected and empty when not.
- GUI: one dialog for the NTNU password, then the system prompt
  (fingerprint or password). The sudo fallback dialog is gone, and the
  computer password is no longer written to a temporary file.
- **Project renamed to T-bane** — the tool is unofficial, so neither the
  GUI app name nor the commands carry "NTNU" anymore. Renames: command
  `ntnu-vpn` → `tbane`, GUI `gui/ntnu-vpn-gtk` → `gui/tbane-gtk`, config
  dir `~/.config/ntnu-vpn` → `~/.config/tbane` (migrated automatically on
  first run), env vars `NTNU_*` → `TBANE_*`, app id
  `io.github.cameronlp.ntnuvpn` → `io.github.cameronlp.tbane`, repository
  `ntnu-sshuttle` → `t-bane`.
- GUI status polling uses the CLI's `--status` (exact PID from the daemon
  pidfile) instead of `pgrep`; the status line is shown in the window.
- GUI: subprocess output goes to temporary files, not pipes — a
  `--daemon` child holds inherited pipes open forever, which used to hang
  the connect callback (spinner never stopped). Connect success is now
  confirmed by polling `--status` before reporting it.

### Added

- **New application icon** — the metro roundel (white ring + T, like the
  Oslo T-bane signage) on an NTNU-blue gradient field, GNOME full-color
  style, plus a matching symbolic icon. The About dialog's icon lookup
  was also fixed for GTK 4.10+ (it silently used the stock fallback
  before) and now shows the branded icon when installed.
- **Style switcher in the primary menu** — the round Follow System /
  Light / Dark swatches (GNOME Text Editor / Melange pattern) sit at the
  top of the hamburger menu as a custom popover section; the choice is
  applied live via Adw.StyleManager and persisted as `STYLE=` in the
  config.
- GUI About page with disclaimer and credits (sshuttle, NTNU HPC docs,
  license), with links, under the window menu — plus "Report an issue".
- GUI: **username entry** in the window (prefilled from the config, passed
  as `--user`), shown in the password dialog — local and NTNU usernames no
  longer need to match.
- Desktop entry and SVG icon for the GUI (`gui/*.desktop`, `gui/*.svg`),
  with per-user install instructions in `gui/README.md`.

### Fixed

- **GUI/pkexec connections used the wrong sshuttle** (system 1.3.x — the
  release that crashes on undeliverable --dns replies, sshuttle#1273):
  pkexec does not set SUDO_USER (it sets PKEXEC_UID), so the HOME
  relocation never happened under pkexec, the pidfile landed in /root,
  and sshuttle discovery fell back to /usr/sbin/sshuttle. Full-profile
  GUI connects therefore died on the --dns crash, which looked like
  "connected but nothing reachable". The CLI now also relocates via
  PKEXEC_UID; verified via pkexec --dry-run: the wrapper uses
  ~/.local/bin/sshuttle 2.0.0 again.
- **GUI silently ignored Connect while a tunnel was already up**, so
  switching the profile dropdown and clicking Connect did nothing while
  the status still said "Connected" — to the old profile. It now offers
  "Stop and Reconnect" instead.
- **pkexec/GUI connections failed** (v0.5.0 note): running as root under
  pkexec, `HOME` pointed at `/root`, so the CLI read root's (empty)
  config, defaulted the username to `root`, and could not find the
  user-installed sshuttle. The CLI now relocates to the invoking user's
  home via `SUDO_USER`.

### Removed

- The experimental LLM API key field from the GUI: the tunnel never
  needed it, and testing a key is a one-liner with curl.

## [0.5.0] — 2026-11-30

First tagged release. Live-verified against NTNU (tunnel, `vscode` profile,
ProxyJump SSH); CI green on Linux and macOS runners.

### Added

- `--version`, `--status` (exact PID from the daemon pidfile, pgrep
  fallback; exit 0 = up) and a PID-file-based `--stop` (pattern only as a
  fallback). `--daemon` now passes `--pidfile` automatically.
- `--user` validates its input (simple names only).
- **macOS support in the CLI**: name
  resolution falls back to `dig`/`host` when `getent` is missing, session
  files use `$TMPDIR`, and the local-`10.x` warning uses `route` when `ip`
  is unavailable. Profiles `llm`/`vscode`/`ssh` need no tunnelled DNS.
- **Test suite and CI**: `tests/check.sh` (46 portable, unprivileged
  checks with an isolated config and a fake sshuttle) runs on
  `ubuntu-latest` and `macos-latest`, plus `shellcheck`. Found and fixed a
  bash 3.2 incompatibility (empty-array expansion under `set -u`) and
  restored the `--role` flag lost in the profiles rewrite.
- **GNOME front-end** (`gui/ntnu-vpn-gtk`, GTK4/libadwaita): connect and
  disconnect with `pkexec`, profile/role pickers, per-connection password
  prompt, status polling and notifications. Optional polkit policy included.
- `--pw-file PATH` for front-ends: a session-only password source read for
  this run and never stored.
- **Profiles** — choose what goes through the tunnel:
  `full` (default), `web`, `ssh`, `llm` (only the IDUN LLM API host, resolved
  at runtime), `vscode` (LLM API + login host for Remote-SSH), and `custom`.
  Remembered in the config.
- `--route CIDR` / `--exclude CIDR` (repeatable, remembered) for custom
  routing, with a warning when a local `10.x` LAN overlaps the routed
  `10.0.0.0/8`.
- Environment overrides `NTNU_PROFILE` and `NTNU_LLM_HOST`.
- Documentation set: architecture, development guide, roadmap, contributing.
- This changelog.

## [0.4.0] — 2026-11-30

### Changed

- Relicensed from MIT to **GPL-3.0-or-later**; added SPDX headers to the
  script and a canonical `LICENSE` file.

## [0.3.0] — 2026-11-30

### Changed

- **Password saving disabled** (`SAVE_PASSWORD_ENABLED=0`). `--save-password`
  now refuses and stored passwords are ignored; stale runtime copies are
  removed. SSH prompts on the terminal as before.
- `--forget-password` still clears any previously stored credential.

## [0.2.0] — 2026-11-30

### Added

- `--ansatt` / `--stud` role selection, persisted in
  `~/.config/ntnu-vpn/config`.
- `--user NAME`, `--dry-run`, `--stop`, and pass-through of unknown flags to
  sshuttle.
- Password-saving implementation (keyring or mode-600 fallback, `SSH_ASKPASS`
  delivery from a generated root launcher) — later disabled in 0.3.0.
- `--fuck-cisco`.

### Changed

- Command renamed from `nt-vpn` to `ntnu-vpn`.
- Root launcher replaces `sudo --preserve-env`, avoiding `SETENV` requirements
  and the `secure_path` trap.

## [0.1.0] — 2026-11-30

### Added

- Initial `nt-vpn` wrapper: routes `129.241.0.0/16` and `10.0.0.0/8` plus DNS
  via `login.ansatt.ntnu.no`, using the uv-installed git-master sshuttle to
  avoid the `--dns` crash (`OSError: [Errno 101] Network is unreachable`).
