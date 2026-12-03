# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

`tbane` is a single-file Bash wrapper around [sshuttle](https://sshuttle.readthedocs.io/) that tunnels NTNU's address space (and optionally DNS) through `login.ansatt.ntnu.no` / `login.stud.ntnu.no`, replacing Cisco AnyConnect. `gui/tbane-gtk` is a GTK4/libadwaita Python front-end that only drives the CLI. There is no build step.

Scope rule: tunnelling features belong upstream in sshuttle; this repo owns UX, safety, persistence and docs.

## Commands

```bash
bash tests/check.sh                       # main test suite (what CI runs on Linux + macOS)
shellcheck -S warning tbane tests/check.sh  # lint (CI job)
python3 tests/test_gui_auth.py            # GUI auth logic tests (no display/pkexec; not in CI)
python3 -m py_compile gui/tbane-gtk       # GUI syntax check
bash -n tbane                             # quick syntax check
./tbane --dry-run [flags]                 # writes the launcher, prints it, no sudo/network
cat ~/.config/tbane/run                   # inspect the generated launcher
```

`tests/check.sh` is one flat script of `expect_run` / `expect_absent` / `expect_error` assertions against the generated launcher; there is no per-test selector. To check one behaviour, run the equivalent `./tbane --dry-run ...` by hand with the same isolation the script uses (`XDG_CONFIG_HOME`, `XDG_RUNTIME_DIR`, `SSHUTTLE_BIN` pointed at a temp dir and a fake sshuttle). The `llm`/`vscode` profile tests auto-skip when `llm.hpc.ntnu.no` doesn't resolve.

**Do not run `./tbane --dry-run` with flags against the real config**: flags like `--profile`, `--role`, `--user`, `--route`, `--exclude` persist to `~/.config/tbane/config` even in dry-run. Use the env isolation above. Never run `--stop` or a real connect unprompted (needs sudo and NTNU 2FA, and `--stop` matches by login host).

## Architecture (big picture)

Full detail: `docs/ARCHITECTURE.md`. The key ideas that span the code:

- **Flow in `tbane`** (kept top-to-bottom on purpose): root→invoking-user relocation → config load → arg parse → resolve role/user/profile → pick sshuttle binary → optional credentials → generate launcher → `exec sudo <launcher>`. `--dry-run` stops after generating the launcher.
- **Precedence**: config file < env (`TBANE_ROLE`, `TBANE_USER`, `TBANE_PROFILE`, `TBANE_LLM_HOST`, `TBANE_DNS`) < flags; `TBANE_LOGIN=user@host` overrides role+user entirely. Flags that change settings are persisted via `save_config` (plain `KEY=VALUE`: `ROLE`, `USER_NAME`, `PROFILE`, `ROUTES`, `EXCLUDE`, plus GUI-only `STYLE` which the CLI must preserve untouched). A guessed username (`USER_KNOWN=0`) is never saved.
- **Profiles** map to routes + DNS: `full`/`web` use `--dns --to-ns 129.241.0.200`; `ssh`, `llm`, `vscode`, `custom` do not. `llm`/`vscode` resolve hostnames to `/32` routes at runtime.
- **The sudo boundary**: instead of `sudo --preserve-env`, the script writes a 0700 launcher at `~/.config/tbane/run` that exports exactly what sshuttle needs and execs sshuttle **by absolute path** (avoids `SETENV` requirements and `secure_path` picking the buggy distro sshuttle). Anything written into the launcher must go through `printf '%q'`. The launcher contains paths, never secrets.
- **sshuttle selection**: prefers the uv-installed git-master build (`~/.local/bin/sshuttle`, override with `SSHUTTLE_BIN`) because released sshuttle dies on undeliverable `--dns` replies.
- **Running as root** (pkexec from the GUI, or `sudo tbane`): the top of the script resolves the invoking user from `SUDO_USER` or `PKEXEC_UID` and resets `HOME` so config, pidfile and sshuttle lookup are the user's, not root's.
- **Passwords**: `--save-password` stores the password only in the OS keyring (macOS Keychain via `security`, Linux via `secret-tool`); no plain-text fallback. Root can't read the user's keyring, so the lookup happens before `sudo` and a mode-600 runtime copy is handed to the generated askpass helper, which answers only password prompts (2FA/other prompts go to `/dev/tty`) and deletes the copy on first use (`TBANE_PW_ONESHOT=1`). Front-ends use `--pw-file PATH` instead, a per-session file the wrapper never stores. Tests must keep `TBANE_KEYRING=none` so they never touch the real keychain.
- **GUI** (`gui/tbane-gtk`): runs `pkexec tbane --profile P --role R --user U --pw-file <tmpfs file> --daemon`, polls `tbane --status` (exit 0 UP, 2 CONNECTING, 1 DOWN), disconnects with `pkexec tbane --stop`. It must not handle routes, firewall rules or credentials itself; logic belongs in the CLI. Tests load it as a module via `SourceFileLoader`, so it must stay importable without a display.

## Conventions

- Bash with `set -euo pipefail`, quoted expansions, arrays for lists, errors via `die` (prefix `tbane:`).
- **Must run on macOS bash 3.2**: expanding a possibly-empty array under `set -u` fails there, so guard with `${arr[@]+"${arr[@]}"}`. The macOS CI runner enforces this.
- No new runtime dependencies without a fallback and a `docs/ROADMAP.md` entry.
- Adding an option: add to `usage()`, handle in the arg `case` before the catch-all (unknown args pass through to sshuttle), validate with `die`, persist only non-secret stable settings, add a `tests/check.sh` assertion.
- Every behaviour change: update `CHANGELOG.md` under `[Unreleased]` and the matching doc — flags → `README.md` options table; internal flow/security/sudo boundary → `docs/ARCHITECTURE.md`; tests/release → `docs/DEVELOPMENT.md`; planned work → `docs/ROADMAP.md`.
- Release: bump `VERSION=` in `tbane`, run `bash tests/check.sh`, move changelog items, tag `v0.x.0`.
