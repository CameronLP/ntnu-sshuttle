# Roadmap / development plan

Status: **0.4.x, pre-release.** No tags yet. This plan is a set of small,
independently shippable steps — not a promise of dates.

## Vision

The obvious way for anyone at NTNU to get campus-only access from home:

```
git clone … && ln -s …/tbane ~/bin/ && tbane
```

No GUI client, no 300 MB installer, no per-department copy-paste of shell
snippets. Safe by default, readable by anyone who wants to audit what runs as
root.

## Principles

1. **Thin wrapper.** sshuttle does the tunnelling; this repo handles UX.
2. **Least privilege.** Root only runs a generated launcher; secrets stay in
   the user context.
3. **Safe defaults.** No secrets stored; no silent behaviour changes.
4. **Auditable.** One Bash file, no build, no hidden network calls.
5. **University first.** Works for `ansatt` and `stud`; docs in English so
   international staff can use it.

## Milestones

### M0 — Working wrapper (done)

- [x] `tbane` with `--ansatt` / `--stud`, persisted role and username
- [x] Prefer git-master sshuttle (fixes the `--dns` crash)
- [x] `--dry-run`, `--stop`, pass-through sshuttle flags
- [x] README, architecture notes, changelog, GPL-3.0
- [ ] Tag `v0.4.0` once docs settle

### M1 — Hardening

Goal: confidence without root.

- [x] `shellcheck` clean and wired into CI (GitHub Actions)
- [x] Automated tests for argument/config parsing (`tests/check.sh`, 42
      checks, run in CI on Linux **and** macOS)
- [x] `tbane --status`: tunnel up/down, exact PID from the daemon pidfile,
      pgrep fallback, exit 0 when up
- [x] `--stop` uses the PID file (written automatically with `--daemon`),
      falling back to the pattern only if needed
- [x] `--version`
- [x] Profiles (`full`/`web`/`ssh`/`llm`/`vscode`/`custom`) for common
      remote-work workflows
- [x] Validate `--user`/host input (no whitespace, no shell metacharacters)
- [ ] Man page (`tbane.1`) generated from `usage()` or hand-written
- [ ] Man page (`tbane.1`) generated from `usage()` or hand-written
- [ ] `--version` (currently absent)

Acceptance: a contributor can clone, run `make check` (or `./check.sh`), and
get a green result without sudo or an NTNU account.

### M2 — Credentials without footguns

Goal: optional convenience that cannot silently break 2FA.

Current state: `--save-password` stores the password in the OS keyring
(macOS Keychain or libsecret) only; the askpass helper answers password
prompts only and never retries, so 2FA prompts go to the terminal.

Preferred design — **authenticate once, reuse the SSH connection**:

- [ ] On first run, open an SSH `ControlMaster` interactively in the user
      context (tty available), with `ControlPersist` (e.g. 8h).
- [ ] Generate the launcher with `--ssh-cmd "ssh -o ControlPath=…"` so
      sshuttle reuses the master; no password ever reaches root.
- [ ] `tbane --logout` closes the master.
- [x] Askpass answers only password prompts; one-time codes and retries go
      to the terminal.
- [ ] Document key-based login as the preferred path if NTNU permits it.

Acceptance: a user with 2FA can reconnect for 8 hours without re-prompting,
and no password is written anywhere.

### M3 — Distribution

- [ ] Decide public repo vs. NTNU GitLab mirror (or both)
- [ ] `install.sh` (symlink + sshuttle bootstrap, idempotent, `--dry-run`)
- [ ] macOS notes (brew sshuttle, `security` keychain fallback if M2 needs it)
- [ ] WSL notes
- [ ] Short "for departments" page: how to point at another login host
- [ ] Consider packaging (COPR/AUR/Homebrew tap) only if demand appears

Acceptance: a colleague who has never seen the repo can install in under two
minutes from the docs alone.

### M4 — Operations (only if needed)

- [ ] Optional `systemd --user` unit (`tbane.service`) for auto-connect
- [ ] NetworkManager dispatcher hook (connect on untrusted Wi-Fi, stop on
      campus)
- [ ] Health check / restart on drop (`--daemon` supervision)
- [ ] IPv6: document the leak explicitly; optionally add a `--disable-ipv6`
      helper that sets and restores the sysctl

These are nice-to-have; each adds failure modes, so they stay opt-in.

## Backlog (prioritised)

| P | Item | Effort | Notes |
| --- | --- | --- | --- |
| P0 | CI: shellcheck + syntax + parser tests | S | GitHub Actions, no secrets |
| P0 | `--version` | XS | `VERSION=` in script |
| P0 | PID-file based `--stop` | S | Avoid killing unrelated tunnels |
| P0 | `--status` | S | Read PID file, show `pgrep` fallback |
| P1 | ControlMaster-based auth (M2) | M | Replaces password storage |
| P1 | Man page | S | Keep in sync with `usage()` |
| P2 | `install.sh` | S | Idempotent, checks uv/sshuttle |
| P2 | Public/uni distribution | XS | Policy check first |
| P2 | systemd user unit | M | Opt-in |
| P3 | IPv6 handling | M | sshuttle is IPv4-only; document first |
| P3 | Package builds | M | Only with demand |

Effort: XS < 1h, S ≈ half day, M ≈ 1–3 days.

## Risks

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Release sshuttle crashes on `--dns` | Tunnel dies | Prefer git-master; document; pin option |
| `10.0.0.0/8` overlaps home/office LAN | Local devices unreachable | Warn + `--exclude`; detect default route |
| `pkill -f` matches another sshuttle | Kills someone else's tunnel | PID file (`M1`) |
| Password storage + 2FA | Auth failures, secret exposure | Keyring only, password prompts only, no retry; ControlMaster design |
| NTNU changes ranges/login hosts | Broken routing | Keep values in one place; doc how to override |
| Running as root | Privilege risk | Launcher contains no secrets; small auditable script |
| Repo license/ownership questions | Distribution friction | GPL-3.0; confirm personal-work status with NTNU if needed |

## Open questions

1. Does `login.ansatt.ntnu.no` ever require keyboard-interactive 2FA? If yes,
   M2's ControlMaster design is mandatory, not optional.
2. Are there NTNU ranges outside `129.241.0.0/16` and `10.0.0.0/8` that people
   actually need (e.g. `128.39.0.0/16`)? Collect real examples before widening.
3. Is publishing inside NTNU (GitLab) preferred over a public GitHub repo?
4. Is WSL/macOS support in scope, or Linux-only?

### M5 — GNOME front-end (started)

Goal: point-and-click for colleagues who don't want a terminal.

- [x] `gui/tbane-gtk`: connect/disconnect via `pkexec`, profile and role
      pickers, per-connection GUI password prompt (`--pw-file`), status
      polling, notifications
- [x] Status from the CLI (`tbane --status`, exact PID) instead of
      `pgrep` guessing
- [x] Optional polkit policy (`auth_admin_keep`) and security notes
- [x] `.desktop` entry and an SVG icon; install instructions in
      `gui/README.md`
- [ ] Autostart option (XDG autostart) and connect-on-start
- [ ] Decide packaging: repo + `install.sh`, COPR, or Flatpak (needs the
      host-spawn workaround for sshuttle's firewall rules)
- [ ] Status from the CLI (`--status --json`) instead of `pgrep` guessing

### M6 — macOS support (started)

The CLI is written portably (Bash 3.2 compatible, `dig`/`host` fallbacks for
name resolution, `$TMPDIR`, `route`-based LAN warning). What is left:

- [x] CI passes on macOS runners (bash 3.2): caught and fixed the
      empty-array/`set -u` incompatibility
- [ ] Verify on real Apple hardware: sshuttle `pf` method, `sudo` flow, all
      profiles; especially `--dns` behaviour for `full`/`web`
- [ ] Homebrew formula/tap (needs the repo public)
- [ ] Optional: small SwiftUI menu-bar app driving the same CLI (same thin
      front-end pattern as the GTK app)

## How to contribute

See [CONTRIBUTING](../CONTRIBUTING.md). Small PRs, one concern each; update
the changelog and the docs that describe the changed behaviour.
