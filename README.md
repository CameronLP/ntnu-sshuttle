# ntnu-sshuttle

Reach NTNU's internal network from outside campus **without Cisco AnyConnect**,
using [sshuttle](https://github.com/sshuttle/sshuttle) over a normal SSH
connection to NTNU's login host.

`ntnu-vpn` routes NTNU's address space and DNS through `login.ansatt.ntnu.no`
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
git clone <this-repo> ~/Projects/ntnu-sshuttle    # or use the existing checkout
ln -s ~/Projects/ntnu-sshuttle/ntnu-vpn ~/bin/ntnu-vpn
```

`~/bin` is normally already on `PATH`.

## Usage

```bash
ntnu-vpn                    # connect as ansatt (default)
ntnu-vpn --stud             # connect as student
ntnu-vpn --daemon           # run in the background
ntnu-vpn --stop             # stop a running tunnel
ntnu-vpn --dry-run          # print what would run
ntnu-vpn --help
```

The first run asks for nothing but your sudo password (and NTNU's password on
the SSH prompt). Ctrl+C stops a foreground tunnel.

### Roles: ansatt or stud

```bash
ntnu-vpn --ansatt           # login.ansatt.ntnu.no (default)
ntnu-vpn --stud             # login.stud.ntnu.no
```

The choice **persists** in `~/.config/ntnu-vpn/config`, so you only pass it
once. `--user NAME` sets the NTNU username (default: your local `$USER`) and
persists too. Environment variables override the config, flags override both:

| Layer | Role | Username |
| --- | --- | --- |
| config | `ROLE=` | `USER_NAME=` |
| environment | `NTNU_ROLE` | `NTNU_USER` |
| flag | `--ansatt` / `--stud` | `--user` |

`NTNU_LOGIN=user@host` overrides everything (role and username).

## Saving the password

> **Disabled for now.** `--save-password` refuses and stored passwords are
> ignored, so ssh prompts you normally. The rest of this section documents the
> mechanism for when it is re-enabled (`SAVE_PASSWORD_ENABLED=1` in the
> script). `--forget-password` still works, so you can remove anything stored
> earlier.

Normally ssh asks for your NTNU password on every new connection. To store it:

```bash
ntnu-vpn --save-password     # prompts once, stores it, then connects
ntnu-vpn --forget-password   # delete the stored password
ntnu-vpn --no-password       # ignore the stored password for one run
```

How it is stored:

| Condition | Where | Notes |
| --- | --- | --- |
| `secret-tool` available | system keyring (GNOME Keyring / KWallet via libsecret) | preferred |
| no keyring tool | `~/.config/ntnu-vpn/password` | plain text, mode 600, warning printed |

While a tunnel runs, a mode-600 copy exists in
`$XDG_RUNTIME_DIR/ntnu-vpn-$UID.pw` (tmpfs, cleared on logout) because ssh is
started by root via `sudo` and cannot read your keyring. `--stop` and
`--forget-password` remove it.

**Security notes**

- Saving the password means it is available to anything running as you until
  you `--forget-password`. If you use a hardware token / OTP prompt on SSH,
  do **not** save the password: the askpass helper would answer the OTP prompt
  with the password. Use `--no-password` or skip saving in that case.
- Prefer SSH keys if NTNU allows them; the launcher passes `SSH_AUTH_SOCK`
  through, so agent-based login works without storing anything.

## Options

| Option | Effect |
| --- | --- |
| `--ansatt` / `--stud` | select login host (persisted) |
| `--role ansatt\|stud` | same, explicit form |
| `--user NAME` | NTNU username (persisted) |
| `--save-password` | **disabled for now** — refuses and does not store |
| `--forget-password` | remove a stored password (still works) |
| `--no-password` | ignore stored password this run |
| `--stop` | stop a running tunnel |
| `--dry-run` | print the command that would run |
| `--fuck-cisco` | express an opinion, then exit |
| `-h`, `--help` | usage |
| anything else | passed through to sshuttle, e.g. `--daemon`, `-vv` |

## Files

| Path | Purpose |
| --- | --- |
| `~/.config/ntnu-vpn/config` | persisted `ROLE` and `USER_NAME` |
| `~/.config/ntnu-vpn/password` | plaintext fallback only (mode 600), unused while disabled |
| `~/.config/ntnu-vpn/askpass` | generated ssh askpass helper (only when enabled) |
| `~/.config/ntnu-vpn/run` | generated root launcher (paths only, no secret) |
| `$XDG_RUNTIME_DIR/ntnu-vpn-$UID.pw` | runtime password copy (mode 600), only when enabled |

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
4. With `--dns`, ssh needs the password without a tty. When password saving is
   enabled, the launcher points `SSH_ASKPASS` at the generated helper, which
   reads the runtime copy; otherwise ssh prompts on the terminal as usual.

## Verify

```bash
curl -I https://innsida.ntnu.no                     # internal web
getent hosts some-internal-host.somedep.ntnu.no     # NTNU DNS
ssh some-host.somedep.ntnu.no                       # direct, no jumphost
```

Use `curl`/`ssh`, not `ping`: sshuttle only proxies TCP.

## Troubleshooting

### `OSError: [Errno 101] Network is unreachable` in `dns_done`

You are running a released sshuttle. Install the git-master build (see above).
The same traceback otherwise kills the tunnel immediately after
`Connected to server`.

### `sudo` runs an old sshuttle

`sudo` uses `secure_path`, so `sudo sshuttle` ignores your shell `PATH`. This
script always calls the launcher by absolute path; if you run sshuttle by hand,
use the full path (`sudo ~/.local/bin/sshuttle ...`).

### Password rejected / too many prompt retries

The stored password is stale. Run `ntnu-vpn --forget-password`, then
`ntnu-vpn --save-password`. If NTNU started asking for a second factor, use
`--no-password`.

### No keyring / no D-Bus session

`--save-password` falls back to `~/.config/ntnu-vpn/password` with a warning.
Install `libsecret` (`secret-tool`) to use the keyring instead.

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
$ ntnu-vpn --fuck-cisco

  Fuck you, Cisco.

  Sent from an SSH tunnel that costs nothing, installs nothing, and
  does not need a 300 MB GUI client. sshuttle, you beautiful thing.
```

AnyConnect never asked how we felt. We're telling it anyway.

## License

GPL-3.0-or-later — see [LICENSE](LICENSE).
Copyright (C) 2026 Cameron L. Penne.
