# Development plan

Last updated: 2026-12-01. Latest release: v0.5.0. `main` has unreleased fixes
and the T-bane rename (see [CHANGELOG](../CHANGELOG.md)).

Each release below is a set of small changes that can ship on their own. The
order is the plan; there are no dates. Effort: **S** under half a day, **M**
one to three days, **L** more.

## Goal

Anyone at NTNU can reach campus-only services from home with one install and
one login, on Linux or macOS, without AnyConnect.

## Principles

1. **Thin wrapper.** sshuttle does the tunnelling; this repo handles UX.
2. **Least privilege.** Root runs as little as possible, and no secrets are
   stored.
3. **Leave the system alone.** No changes to PAM, sudoers or polkit rules
   unless the user installs them. Use the login prompt the computer already
   has.
4. **Work on any network.** Do not assume IPv4, IPv6 or a home router works.
5. **Auditable.** One Bash file for the CLI, no build step.

## Where things stand

| Area | State |
| --- | --- |
| CLI on Linux | Works. 51 checks in CI. |
| CLI on macOS | Checks pass in CI. On a real Mac, login has been reached; tunnel and DNS are not confirmed. |
| GNOME app | Connects and disconnects. Logic tests exist but CI does not run them. |
| Login | NTNU password each time, then sudo or the system prompt. Password saving is disabled. |
| Install | Manual: clone, symlink, install sshuttle with `uv`. |
| IPv6 | SSH can use it. The tunnel carries IPv4 only. |

## Known problems

| # | Problem | Effort | Target |
| --- | --- | --- | --- |
| 1 | A wrong password in the app is sent three times, because the askpass helper answers every retry. Can trigger login blocking. Set `NumberOfPasswordPrompts=1` when askpass is used. | S | 0.6 |
| 2 | `--stop` while connecting leaves `ssh` running, which then keeps trying to log in. | S | 0.6 |
| 3 | `askpass` ends up owned by root in the user's config directory, so a later `--pw-file` run as the user cannot rewrite it. | S | 0.6 |
| 4 | Compiled `gui/__pycache__` files are tracked in git. | S | 0.6 |
| 5 | Docs are stale: `--status` and the `vscode` profile are missing from the options table, and the idle-drop advice still points at `~/.ssh/config`. | S | 0.6 |
| 6 | NTNU hosts reached over IPv6 bypass the tunnel, so an IPv6-capable internal site can fail while connected. | M | 0.7 |
| 7 | With `--dns`, replies to IPv6 link-local clients fail (`failed to send DNS reply … Network is unreachable`). Effect on name lookup is not yet known. | M | 0.7 |
| 8 | The app does not report a tunnel that drops, and nothing reconnects after sleep or a network change. | M | 0.7 |
| 9 | Without a pidfile, `--status` and `--stop` match processes by name and login. | S | 0.7 |
| 10 | The app runs `--status` on the UI thread every two seconds. | S | 0.7 |
| 11 | A remembered `--route` or `--exclude` can only be removed by editing the config. | S | 0.7 |
| 12 | sshuttle is installed from an unpinned git branch: an upstream change can break or alter what runs as root. | S | 0.7 |
| 13 | The script and `~/.config/tbane/run` are user-writable but run as root. | M | 0.9 |

## Releases

### 0.6: first real T-bane release

Goal: everyone is on the fixed, renamed version.

- [x] Connects when IPv4 or IPv6 is broken; keepalives
- [x] `--status` and spinner are accurate; pidfile is kept
- [x] One login dialog in the app, then the system prompt
- [x] Username asked on first run
- [x] New icons; connection tests in the README
- [ ] Ask ansatt or stud on first run, together with the username (S)
- [ ] Known problems 1–5
- [ ] Run `tests/test_gui_auth.py` in CI (S)
- [ ] Confirm a full tunnel on a real Mac: `full`, `web`, `llm`, `--stop`
- [ ] Confirm the app on a computer without a fingerprint reader

Done when: the README's *Verify* tests pass on one Linux and one Mac computer.

### 0.7: reliable connection

Goal: connect once and forget about it.

- [ ] Detect a dropped tunnel and notify (M)
- [ ] Optional reconnect after sleep or network change (M, needs 0.8 to avoid
      asking for a password each time)
- [ ] Decide on IPv6: route NTNU's IPv6 range, or document and detect it (M)
- [ ] `tbane --check`: tests login host over IPv4 and IPv6, sshuttle version,
      leftover processes, and whether traffic uses the tunnel (M)
- [ ] Pin sshuttle to a tested commit (S)
- [ ] Known problems 6–11

Done when: a laptop survives sleep and a network change, or says clearly that
it is disconnected; and `tbane --check` output is enough to diagnose a report.

### 0.8: log in once

Goal: fewer password prompts, and no NTNU password reaching root.

- [ ] Open one SSH connection as the user (`ControlMaster`, `ControlPersist`)
      and let sshuttle reuse it through `--ssh-cmd` (M)
- [ ] `tbane --logout` closes it (S)
- [ ] Use the same connection from the app, replacing the password file (M)
- [ ] Document SSH keys, if NTNU allows them (S)
- [ ] Remove the disabled password-saving code and its README section (S)

Done when: reconnecting within eight hours asks for no NTNU password, and
accounts with a second factor work.

### 0.9: easy install

Goal: install in two minutes from the README alone.

- [ ] `install.sh`: installs the CLI, sshuttle, desktop entry and icons; safe
      to rerun; `--uninstall` (M)
- [ ] Install to a root-owned path, with the polkit policy matching it
      (fixes problem 13) (M)
- [ ] Homebrew tap for macOS (M)
- [ ] COPR package for Fedora (M)
- [ ] Man page (S)

Done when: someone new to the project installs and connects without help, on
both platforms.

### 1.0

- [ ] No open problems that stop someone connecting
- [ ] Flags and config format considered stable
- [ ] Used for a month by several people, both ansatt and stud, on Linux and
      macOS

## Later, only with demand

- macOS menu bar app driving the same CLI
- `systemd --user` unit or autostart
- Connect on untrusted Wi-Fi, disconnect on campus
- WSL notes; AUR and Flatpak packages
- Other universities' login hosts

## Not planned

- Reimplementing the tunnel, or per-program routing
- Storing the NTNU password
- Changing the computer's login settings
- Windows without WSL

## Risks

| Risk | Response |
| --- | --- |
| NTNU changes login hosts, ranges or SSH rules | Keep values in one place; `--check` reports it |
| NTNU requires a second factor on SSH | 0.8 design, which keeps a real prompt |
| NTNU objects to tunnelling through the login hosts | Ask before promoting the tool widely |
| sshuttle breaks or is abandoned | Pin a tested commit; keep the wrapper thin |
| `10.0.0.0/8` overlaps a home or office network | Warning, `web` profile, `--exclude` |

## Open questions

1. Do the login hosts ever ask for a second factor, and for whom?
2. Is this use of the login hosts acceptable to NTNU's IT department?
3. Does NTNU have internal-only services on IPv6, or outside
   `129.241.0.0/16` and `10.0.0.0/8`?
4. Why can a network refuse IPv4 SSH to the login host while IPv6 works? Seen
   once, from a Mac; cause unknown.

## Working on it

See [DEVELOPMENT](DEVELOPMENT.md) and [CONTRIBUTING](../CONTRIBUTING.md). Pick
the first open item in the earliest release; tick it here in the same change.
