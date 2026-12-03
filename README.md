<p align="center">
  <img src="gui/io.github.cameronlp.tbane.svg" width="128" height="128" alt="T-bane logo: a blue metro train in a tunnel">
</p>

# t-bane

Reach NTNU's internal network from outside campus **without Cisco AnyConnect**,
using [sshuttle](https://github.com/sshuttle/sshuttle) over a normal SSH
connection to NTNU's login host.

> **T-bane** — Norwegian shorthand for *tunnelbane*, the Oslo metro: your
> traffic rides a tunnel to campus. The project is **unofficial** and not
> affiliated with NTNU, Sikt or Cisco — hence no "NTNU" in its name; see the
> About page in the GUI for the full disclaimer and credits.

`tbane` routes NTNU's address space and DNS through `login.ansatt.ntnu.no`
or `login.stud.ntnu.no`, so internal services — Innsida, Idun,
`*.hpc.ntnu.no`, lab machines, internal web apps — behave as if you were on
campus. Everything else keeps using your normal connection.

```
laptop ──ssh+2FA──▶ login.(ansatt|stud).ntnu.no ──▶ 129.241.0.0/16 + 10.0.0.0/8
   └──── other traffic ────▶ internet (unchanged)
```

## Why not just the distro sshuttle?

Distro packages (and the latest release, 2.0.0) contain an old bug: with
`--dns`, a single DNS reply that cannot be delivered (e.g. after a network
change, or with IPv6 nameservers) raises
`OSError: [Errno 101] Network is unreachable` in `dns_done()` and **kills the
whole tunnel**. The fix is in git master
([#1273](https://github.com/sshuttle/sshuttle/pull/1273),
[#1318](https://github.com/sshuttle/sshuttle/pull/1318)) but not yet in a
release. This script therefore prefers a git-master build installed with `uv`.

## Requirements

- Linux or macOS with `sudo` (sshuttle installs firewall rules)
- An NTNU account with SSH access to `login.ansatt.ntnu.no` /
  `login.stud.ntnu.no`
- sshuttle from git master:

```bash
uv tool install --force git+https://github.com/sshuttle/sshuttle
```

## Install

```bash
git clone <this-repo> ~/Projects/t-bane    # or use the existing checkout
ln -s ~/Projects/t-bane/tbane ~/bin/tbane
```

`~/bin` is normally already on `PATH`.

## Usage

```bash
tbane                    # "full" profile (default)
tbane --profile llm      # only the IDUN LLM API host
tbane --stud             # connect as student
tbane --daemon           # run in the background
tbane --stop             # stop a running tunnel
tbane --dry-run          # print what would run
tbane --help
```

The first run in a terminal asks for your NTNU username and remembers it. Every
run asks for your sudo password (and NTNU's password on the SSH prompt). Ctrl+C stops a foreground tunnel.

## Profiles — choose what goes through the tunnel

sshuttle routes by **destination**, so the profile decides which destinations
are tunneled; everything else always goes direct. Presets for the common
"working from a remote computer" workflows:

| Profile | Routes | DNS via NTNU | Typical workflow |
| --- | --- | --- | --- |
| `full` *(default)* | `129.241.0.0/16` + `10.0.0.0/8` | yes | everything: intranet, internal-only 10.x services, SSH, LLM API |
| `web` | `129.241.0.0/16` | yes | browser and apps to NTNU web/intranet, without the 10.x ranges |
| `ssh` | `129.241.0.0/16` | no | SSH/SFTP to NTNU hosts (most names resolve via public DNS) |
| `llm` | `llm.hpc.ntnu.no` resolved to a `/32` at runtime | no | VS Code / OpenCode / Claude Code against the IDUN LLM API — the smallest possible tunnel |
| `vscode` | LLM API **+** your login host, each as a `/32` | no | the editor workflow: AI extensions *and* Remote-SSH, nothing else |
| `custom` | only `--route`/`ROUTES` | no | your own list, nothing else |

```bash
tbane --profile llm             # LLM work from an editor; tunnel invisible to the rest
tbane --profile vscode          # editor + Remote-SSH to the login host
tbane --profile web             # intranet afternoon
tbane --profile full            # back to everything
```

The choice is remembered in `~/.config/tbane/config`.

### Extra routes and excludes

```bash
tbane --route 128.39.143.0/24        # add a route (repeatable, remembered)
tbane --exclude 10.0.0.0/24          # keep my local 10.x devices out (remembered)
```

- `--route` **adds** to the profile's routes; use `--profile custom` when you
  want *only* your routes.
- `--exclude` passes sshuttle's `-x`; the wrapper warns if it detects a local
  `10.x` network while routing `10.0.0.0/8`.
- Config keys for power users: `PROFILE`, `ROUTES` (comma-separated),
  `EXCLUDE` in `~/.config/tbane/config`; env overrides `TBANE_PROFILE` and
  `TBANE_LLM_HOST` (default `llm.hpc.ntnu.no`).

### Per-*program* routing

If you truly want "only app X" regardless of destination, that is a different
tool class: use an SSH SOCKS proxy (`ssh -D 1080 login.ansatt.ntnu.no`) and
point the app at it (VS Code: `http.proxy`; CLI tools: `proxychains4`). For
LLM and NTNU work, the profiles above are the simpler answer.

### Roles: ansatt or stud

```bash
tbane --ansatt           # login.ansatt.ntnu.no (default)
tbane --stud             # login.stud.ntnu.no
```

The choice **persists** in `~/.config/tbane/config`, so you only pass it
once. `--user NAME` sets or changes the NTNU username and persists too. Environment variables override the config, flags override both:

| Layer | Role | Username |
| --- | --- | --- |
| config | `ROLE=` | `USER_NAME=` |
| environment | `TBANE_ROLE` | `TBANE_USER` |
| flag | `--ansatt` / `--stud` | `--user` |

`TBANE_LOGIN=user@host` overrides everything (role and username).

## Saving the password

Normally ssh asks for your NTNU password on every new connection. To save
it in the system keyring:

```bash
tbane --save-password     # prompts once, saves it, then connects
tbane --forget-password   # delete the saved password
tbane --no-password       # ignore the saved password for one run
```

Where it is saved (encrypted by the OS; there is no plain-text fallback):

| System | Keyring | Notes |
| --- | --- | --- |
| macOS | login Keychain (`security`), item `tbane` | asks for the password twice |
| Linux | GNOME Keyring / KWallet via `secret-tool` (libsecret) | install `libsecret-tools` |
| neither | — | `--save-password` refuses, nothing is saved |

`TBANE_KEYRING=macos|secret-tool|none` forces a backend.

ssh is started by root via `sudo` and cannot open your keyring, so on
connect tbane reads the password as you and writes a mode-600 copy to
`$XDG_RUNTIME_DIR/tbane-$UID.pw` (`$TMPDIR` on macOS). ssh's askpass helper
deletes that copy the first time it uses it; `--stop` and the next run
remove a copy that was never used.

**Second factor (2FA).** The helper answers only plain password prompts.
One-time codes, verification codes and host-key questions are asked on the
terminal, so the saved password is never sent as a code. A rejected password
is not retried: the next prompt also goes to the terminal, so a stale saved
password cannot lock your account. Without a terminal (e.g. a 2FA prompt
after `--daemon` has detached), those prompts fail instead.

**Security notes**

- The keyring is unlocked when you log in, so anything running as you can
  read the saved password until you `--forget-password`. It is your NTNU
  single sign-on password, so weigh that against typing it.
- Prefer SSH keys if NTNU allows them; the launcher passes `SSH_AUTH_SOCK`
  through, so agent-based login works without storing anything.

## Options

| Option | Effect |
| --- | --- |
| `--profile full\|web\|ssh\|llm\|custom` | select what gets routed (persisted) |
| `--route CIDR` | add a route, repeatable (persisted) |
| `--exclude CIDR` | exclude a subnet (`-x`), repeatable (persisted) |
| `--ansatt` / `--stud` | select login host (persisted) |
| `--role ansatt\|stud` | same, explicit form |
| `--user NAME` | NTNU username (persisted) |
| `--save-password` | save the NTNU password in the system keyring, then connect |
| `--forget-password` | remove the saved password |
| `--no-password` | ignore the saved password this run |
| `--stop` | stop a running tunnel |
| `--dry-run` | print the command that would run |
| `--fuck-cisco` | express an opinion, then exit |
| `-h`, `--help` | usage |
| anything else | passed through to sshuttle, e.g. `--daemon`, `-vv` |

## Files

| Path | Purpose |
| --- | --- |
| `~/.config/tbane/config` | persisted `ROLE`, `USER_NAME`, `PROFILE`, `ROUTES`, `EXCLUDE` |
| `~/.config/tbane/password` | plain text from older versions; removed by `--save-password` / `--forget-password`, never read |
| `~/.config/tbane/askpass` | generated ssh askpass helper |
| `~/.config/tbane/run` | generated root launcher (paths only, no secret) |
| `$XDG_RUNTIME_DIR/tbane-$UID.pw` | runtime password copy (mode 600), deleted on first use |

## How it works

1. Resolves the login host from the role, and a stored password if present.
2. Writes a small launcher script and runs it with `sudo`. Doing this instead
   of `sudo --preserve-env` avoids needing `SETENV` rights in sudoers, and
   invoking the launcher by absolute path avoids the `sudo` `secure_path` trap
   (otherwise `sudo sshuttle` runs an old distro binary even when a newer one
   is earlier in your `PATH`).
3. sshuttle opens an SSH connection to the login host and installs firewall
   rules that send `129.241.0.0/16` and `10.0.0.0/8` plus DNS (via
   `--to-ns 129.241.0.200`) through it.
4. With `--dns`, ssh needs the password without a tty. With a saved
   password, the launcher points `SSH_ASKPASS` at the generated helper, which
   reads the runtime copy for password prompts and asks on the terminal for
   anything else; otherwise ssh prompts on the terminal as usual.

## Verify

First check that the tunnel is up:

```bash
tbane --status          # UP (exit 0), CONNECTING (exit 2) or DOWN (exit 1)
```

### From outside NTNU

```bash
curl -4 -I https://innsida.ntnu.no                  # internal web
getent hosts some-internal-host.somedep.ntnu.no     # NTNU DNS (full, web)
ssh some-host.somedep.ntnu.no                       # direct, no jumphost
```

Pick a host that fails without the tunnel; some NTNU sites are public.

### From any network, including NTNU's

On campus, Eduroam or another VPN, NTNU hosts answer with or without the
tunnel, so reaching them proves nothing. Check the path instead.

**Watch sshuttle accept the connection** (no extra account needed). Stop any
running tunnel with `tbane --stop`, then in one terminal:

```bash
TBANE_PROFILE=llm tbane -v      # this run only; your saved profile is kept
```

When it says `Connected to server.`, run in another terminal:

```bash
curl -4 -sS -o /dev/null https://llm.hpc.ntnu.no    # should use the tunnel
curl -4 -sS -o /dev/null https://example.com        # should not
```

The first command must add a line like this in the first terminal, and the
second must not:

```
c : Accept TCP: 192.0.2.10:51234 -> 129.241.121.18:443.
```

No such line means the traffic went direct. Press Ctrl+C to stop.

**Compare the source address** (also works with the GUI or `--daemon`). Use
profile `full`, `web` or `ssh`, and any NTNU machine you can log in to other
than the login host, for example Idun:

```bash
ssh USER@idun-login1.hpc.ntnu.no 'echo $SSH_CONNECTION'
```

The first address is where the connection came from. With the tunnel up it
belongs to NTNU's login host; after `tbane --stop` it is your own. If it does
not change, the tunnel is not being used.

Notes:

- Use `curl` or `ssh`, not `ping`: sshuttle does not carry ICMP.
- Keep `-4`: tbane routes IPv4 only, and NTNU hosts reached over IPv6 bypass
  the tunnel.

### Remote VS Code (Remote-SSH to lab machines)

Two ways, pick either:

- **Profile `full` (or `ssh`)** — the lab subnet (`129.241.0.0/16`) goes
  through the tunnel, so VS Code's direct connections to e.g.
  `aulus2.ies.ntnu.no` just work.
- **Any profile + ProxyJump** — add a jump through the login host to your
  `~/.ssh/config`, and VS Code works no matter what is routed (even with
  no tunnel, since the login host is publicly reachable):

  ```sshconfig
  Host aulus2.ies.ntnu.no
      User camerop
      ProxyJump camerop@login.ansatt.ntnu.no
  ```

  The `vscode` profile relies on this: it routes only the LLM API host
  and the login host, on purpose.

## Troubleshooting

### GUI says Connected, but NTNU hosts are unreachable

Two known traps, both fixed but worth knowing:

1. **The pkexec-launched tunnel used the distro sshuttle (1.3.x)**, which
   dies on the first undeliverable DNS reply when `--dns` is active
   (profile `full`). pkexec announces the invoking user via `PKEXEC_UID`
   (not `SUDO_USER`), which older versions of this script didn't handle —
   the fix makes the tunnel use `~/.local/bin/sshuttle` again. Check what
   is actually running: `ps aux | grep sshuttle`.
2. **Clicking Connect while a tunnel is already up used to be a silent
   no-op**, so switching the profile did nothing and the old profile kept
   routing. The GUI now offers "Stop and Reconnect". Check what is
   actually routed: `tbane --status` and `sudo nft list ruleset`.

### `OSError: [Errno 101] Network is unreachable` in `dns_done`

You are running a released sshuttle. Install the git-master build (see above).
The same traceback otherwise kills the tunnel immediately after
`Connected to server`.

### `sudo` runs an old sshuttle

`sudo` uses `secure_path`, so `sudo sshuttle` ignores your shell `PATH`. This
script always calls the launcher by absolute path; if you run sshuttle by hand,
use the full path (`sudo ~/.local/bin/sshuttle ...`).

### Password rejected / too many prompt retries

The saved password is stale (e.g. you changed it in NTNU's password
service). tbane then asks on the terminal; run `tbane --save-password` to
replace the saved one.

### No keyring / no D-Bus session

`--save-password` refuses without a keyring. On Linux, install
`libsecret-tools` (`secret-tool`) and run it from your desktop session.

### Host key prompt

The login host's key must already be known. Connect once manually
(`ssh user@login.ansatt.ntnu.no`) before using saved passwords.

## Caveats

- **TCP only** — no ICMP (`ping`) or general UDP.- **IPv4 only** — IPv6 can leak around the tunnel. If a service misbehaves,
  disable IPv6 while connected
  (`sudo sysctl -w net.ipv6.conf.all.disable_ipv6=1`).
- **Access equals what the login host can reach.** Services firewalled to
  actual VPN client ranges still need AnyConnect.
- Idle drops: add `ServerAliveInterval 30` to `~/.ssh/config`; a
  `ControlMaster`/`ControlPersist` block also reuses one 2FA session.

## GNOME front-end

A small GTK4/libadwaita app drives the CLI — connect button, profile/role
pickers, a GUI password prompt (asked per connection, never stored), status
and notifications:

```bash
gui/tbane-gtk        # run from the repository
```

Privilege escalation goes through `pkexec` (GNOME's native auth dialog), the
password reaches ssh via the CLI's `--pw-file` session mechanism, and
everything else stays in the auditable CLI. Requirements, the optional
polkit policy, security notes and the cross-platform status:
[gui/README.md](gui/README.md).

## macOS

The CLI itself is portable — same script, same profiles — because sshuttle
switches to the macOS `pf` firewall method automatically. The GNOME front-end
is Linux-only, but the terminal workflow is identical:

```bash
# sshuttle from git master (recommended: has the --dns crash fix)
uv tool install --force git+https://github.com/sshuttle/sshuttle

# or from Homebrew (released 2.0.0; still has the old --dns crash)
brew install sshuttle

git clone <this-repo> && ln -s "$PWD/tbane" ~/bin/tbane   # or your PATH dir
tbane --profile llm        # or vscode / ssh / full
```

Notes for macOS:

- `sudo` prompts in the terminal; there is no `pkexec` (that is a GUI/Linux
  concern only).
- Prefer the `llm`, `vscode` and `ssh` profiles: they resolve names with
  `dig`/`host` and skip `--dns` entirely. `full` and `web` rely on `--dns`
  through sshuttle's `pf` method, which needs verification on a real Mac —
  if it misbehaves, use the other profiles and report it.
- The wrapper uses `$TMPDIR` for its session files on macOS (no
  `XDG_RUNTIME_DIR`), and warns about local `10.x` networks via
  `route -n get default`.
- Not yet verified on Apple hardware — see `docs/ROADMAP.md` (M6) for the
  checklist. The Homebrew formula and a possible menu-bar front-end are
  planned there too.

## Documentation

| Document | Contents |
| --- | --- |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Control flow, the sudo/askpass design, security model, ADRs |
| [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) | Local setup, manual test matrix, style, release process |
| [docs/ROADMAP.md](docs/ROADMAP.md) | Development plan: milestones, backlog, risks |
| [CHANGELOG.md](CHANGELOG.md) | Version history |
| [CONTRIBUTING.md](CONTRIBUTING.md) | How to contribute |

Project status: pre-release (`0.x`), no tags yet — see the roadmap.

## References

- NTNU IDUN docs (sshuttle section):
  <https://www.hpc.ntnu.no/idun/documentation/ai-coding-assistant-and-large-language-models-llms-on-idun/>
- NTNU address ranges:
  <https://ntnu.no/wiki/spaces/skyhigh/pages/112276004/External+networks>
- sshuttle docs: <https://sshuttle.readthedocs.io/>

## Fuck you, Cisco

```bash
$ tbane --fuck-cisco

  Fuck you, Cisco.

  Sent from an SSH tunnel that costs nothing, installs nothing, and
  does not need a 300 MB GUI client. sshuttle, you beautiful thing.
```

AnyConnect never asked how we felt. We're telling it anyway.

## License

GPL-3.0-or-later — see [LICENSE](LICENSE).
Copyright (C) 2026 Cameron L. Penne.
