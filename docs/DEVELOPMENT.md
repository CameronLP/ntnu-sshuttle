# Development

## Layout

```
ntnu-sshuttle/
├── ntnu-vpn          # the entire program (Bash)
├── README.md         # user-facing docs
├── CHANGELOG.md
├── CONTRIBUTING.md
├── LICENSE           # GPL-3.0
├── docs/
│   ├── README.md
│   ├── ARCHITECTURE.md
│   ├── DEVELOPMENT.md
│   └── ROADMAP.md
└── .gitignore
```

No build step. Edit `ntnu-vpn`, run it.

## Prerequisites

- Bash 4+ (arrays, `printf %q`)
- `ssh`, `sudo`, and sshuttle: `uv tool install --force git+https://github.com/sshuttle/sshuttle`
- Optional: `secret-tool` (libsecret) for the disabled credential path,
  `shellcheck` for linting

## Running from a checkout

```bash
./ntnu-vpn --help
./ntnu-vpn --dry-run              # no sudo, no network
./ntnu-vpn --dry-run --stud       # inspect the login host
```

`--dry-run` prints the launcher path and the arguments it would run, without
touching sudo or the network. To see what the launcher will do:

```bash
cat ~/.config/ntnu-vpn/run
```

Debugging a real run:

```bash
bash -x ./ntnu-vpn --dry-run      # trace the wrapper
./ntnu-vpn -vv                    # sshuttle verbosity (passed through)
```

## Test matrix

There is no automated suite yet (see
[ROADMAP](ROADMAP.md#m1--hardening)). These checks are cheap and should pass
before every commit:

```bash
bash -n ntnu-vpn                       # syntax
shellcheck ntnu-vpn                    # if installed
./ntnu-vpn --help                      # exits 0, mentions all flags
./ntnu-vpn --dry-run                   # prints sudo <runner>
./ntnu-vpn --save-password; echo $?    # must be 1 while disabled
```

Behaviour checks (safe, no tunnel):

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
| `NTNU_USER=bob --dry-run` | env beats config |
| `NTNU_ROLE=stud --dry-run` | env beats config |
| `NTNU_PROFILE=llm --dry-run` | env beats config |
| `--user` with no value | exit 1, message |
| `--role nope` | exit 1, message |
| `--forget-password` | removes keyring entry/files, exit 0 |
| `--stop` | **only** when a tunnel you own is running |

Privileged/manual (needs the account and 2FA):

1. `ntnu-vpn` connects; `curl -I https://innsida.ntnu.no` works.
2. `getent hosts <internal-name>` resolves through NTNU DNS.
3. `ntnu-vpn --daemon` then `ntnu-vpn --stop` leaves no sshuttle processes.
4. Reconnect after a network change does not kill an established tunnel.

### Housekeeping during tests

- `--dry-run` with flags persists `ROLE`/`USER_NAME`/`PROFILE`/`ROUTES`/
  `EXCLUDE`. Restore your real values afterwards, e.g.
  `ntnu-vpn --ansatt --user <you> --profile full --dry-run`, and hand-edit
  `ROUTES=`/`EXCLUDE=` back to empty in `~/.config/ntnu-vpn/config` (there is
  no flag that removes a remembered route yet).
- Never leave a simulated `~/.config/ntnu-vpn/password` behind: it would be
  used by a future enabled build.
- Do not run `--stop` while someone else's tunnel is up; it matches by login
  host.

## GUI checks

```bash
python3 -m py_compile gui/ntnu-vpn-gtk        # syntax
python3 - <<'EOF'                             # logic without opening a window
from importlib.machinery import SourceFileLoader
m = SourceFileLoader("ntnu_vpn_gtk", "gui/ntnu-vpn-gtk").load_module()
assert m.find_cli(), "CLI not found"
print("profile:", m.config_value("PROFILE", "full"))
print("tunnel up:", m.tunnel_running())
EOF
```

Manual: run `gui/ntnu-vpn-gtk`, connect with a real profile, watch the status
page flip, disconnect. Do not test while someone else's tunnel is up.

## Style

- Bash, `set -euo pipefail`, quoted expansions, arrays for lists.
- **macOS ships bash 3.2**: expanding an empty array under `set -u` is an
  "unbound variable" error there (bash 4.4+ is fine). Guard every array that
  can be empty with `${arr[@]+"${arr[@]}"}`. CI on macOS runners enforces
  this; `tests/check.sh` catches it locally.
- `printf '%q'` for anything that ends up in the generated launcher.
- One `die()` for user-facing errors, message prefixed `ntnu-vpn:`.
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

1. Bump `VERSION=` in `ntnu-vpn` and run `bash tests/check.sh`.
2. Update `CHANGELOG.md` (move `Unreleased` items under the new version).
3. `git tag -a v0.x.0 -m "v0.x.0"` and push with `git push --tags`.
4. `gh release create v0.x.0 --generate-notes` (or paste the changelog).
5. On GitHub, confirm the license is still detected as GPL-3.0.
