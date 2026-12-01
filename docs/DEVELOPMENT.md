# Development

## Layout

```
t-bane/
├── tbane                     # the CLI (Bash)
├── gui/
│   ├── tbane-gtk             # GNOME app (Python, drives the CLI)
│   ├── *.svg, *.desktop, *.policy
│   └── README.md
├── tests/
│   ├── check.sh              # CLI checks, no sudo or network login
│   └── test_gui_auth.py      # app logic, needs PyGObject and libadwaita
├── docs/
├── README.md
├── CHANGELOG.md
├── CONTRIBUTING.md
└── LICENSE                   # GPL-3.0
```

No build step. Edit `tbane`, run it.

## Prerequisites

- Bash 3.2 or newer
- `ssh`, `sudo`, and sshuttle: `uv tool install --force git+https://github.com/sshuttle/sshuttle`
- Optional: `secret-tool` (libsecret) for the disabled credential path,
  `shellcheck` for linting

## Running from a checkout

```bash
./tbane --help
./tbane --dry-run              # no sudo, no network
./tbane --dry-run --stud       # inspect the login host
```

`--dry-run` prints the launcher path and the arguments it would run, without
touching sudo or the network. To see what the launcher will do:

```bash
cat ~/.config/tbane/run
```

Debugging a real run:

```bash
bash -x ./tbane --dry-run      # trace the wrapper
./tbane -vv                    # sshuttle verbosity (passed through)
```

## Test matrix

Run these before every commit; CI runs the first and third:

```bash
bash tests/check.sh                 # CLI, on Linux and macOS in CI
python3 tests/test_gui_auth.py      # app logic (not in CI yet)
shellcheck -S warning tbane tests/check.sh
```

Behaviour (safe, no tunnel; mostly covered by `tests/check.sh`):

| Check | Expected |
| --- | --- |
| `--profile llm --dry-run` | one `/32` route, no `--dns`, persisted |
| `--profile vscode --dry-run` | two `/32` routes (LLM + login host), no `--dns` |
| `--profile web --dry-run` | `129.241.0.0/16` + `--dns --to-ns` |
| `--profile ssh --dry-run` | `129.241.0.0/16`, no DNS options |
| `--profile custom --dry-run` (no routes) | exit 1, hint about `--route` |
| `--route not-an-ip --dry-run` | exit 1, message |
| `--exclude 192.168.1.0/24 --dry-run` | `-x 192.168.1.0/24` in the runner |
| `--stud --dry-run` | `login.stud.ntnu.no`, persisted |
| `--ansatt --dry-run` | `login.ansatt.ntnu.no`, persisted |
| `--user alice --dry-run` | `alice@login.ansatt.ntnu.no`, persisted |
| `TBANE_USER=bob --dry-run` | env beats config |
| `TBANE_ROLE=stud --dry-run` | env beats config |
| `TBANE_PROFILE=llm --dry-run` | env beats config |
| `--user` with no value | exit 1, message |
| `--role nope` | exit 1, message |
| `--forget-password` | removes keyring entry/files, exit 0 |
| `--stop` | **only** when a tunnel you own is running |

Privileged/manual (needs the account and 2FA):

1. `tbane` connects, and the README's
   [Verify](../README.md#verify) tests show traffic using the tunnel.
2. `getent hosts <internal-name>` resolves through NTNU DNS (`full`, `web`).
3. `tbane --daemon` then `tbane --stop` leaves no sshuttle or ssh processes.
4. Connecting works on a network with broken IPv6, and one with broken IPv4.
5. App: connect, dismiss the system prompt, retry, disconnect.

### Housekeeping during tests

- `--dry-run` with flags persists `ROLE`/`USER_NAME`/`PROFILE`/`ROUTES`/
  `EXCLUDE`. Restore your real values afterwards, e.g.
  `tbane --ansatt --user <you> --profile full --dry-run`, and hand-edit
  `ROUTES=`/`EXCLUDE=` back to empty in `~/.config/tbane/config` (there is
  no flag that removes a remembered route yet).
- Never leave a simulated `~/.config/tbane/password` behind: it would be
  used by a future enabled build.
- Do not run `--stop` while someone else's tunnel is up; it matches by login
  host.

## GUI checks

`python3 tests/test_gui_auth.py` covers authorization results and cleanup
without a window. Manual: run `gui/tbane-gtk`, connect with a real profile,
watch the status and icon change, disconnect. Do not test while someone
else's tunnel is up.

## Style

- Bash, `set -euo pipefail`, quoted expansions, arrays for lists.
- **macOS ships bash 3.2**: expanding an empty array under `set -u` is an
  "unbound variable" error there (bash 4.4+ is fine). Guard every array that
  can be empty with `${arr[@]+"${arr[@]}"}`. CI on macOS runners enforces
  this; `tests/check.sh` catches it locally.
- `printf '%q'` for anything that ends up in the generated launcher.
- One `die()` for user-facing errors, message prefixed `tbane:`.
- No new runtime dependencies without a roadmap entry and a fallback.
- Keep the file readable top-to-bottom: config → helpers → parse → resolve →
  launcher → run.

## Adding an option

1. Add the flag to `usage()`.
2. Handle it in the `case` before the catch-all; validate arguments with `die`.
3. Persist only non-secret, stable settings (see `save_config`).
4. Update `README.md` (options table) and `CHANGELOG.md`.
5. Add a row to the test matrix.
6. If it crosses the sudo boundary, update `docs/ARCHITECTURE.md`.

## Release process

Versions are `0.x` while the interface may still move.

1. Bump `VERSION=` in `tbane` and run `bash tests/check.sh`.
2. Update `CHANGELOG.md` (move `Unreleased` items under the new version).
3. `git tag -a v0.x.0 -m "v0.x.0"` and push with `git push --tags`.
4. `gh release create v0.x.0 --generate-notes` (or paste the changelog).
5. On GitHub, confirm the license is still detected as GPL-3.0.
