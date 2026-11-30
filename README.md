# ntnu-sshuttle

Reach NTNU's internal network from outside campus **without Cisco AnyConnect**,
using [sshuttle](https://github.com/sshuttle/sshuttle) over a normal SSH
connection to NTNU's login host.

`nt-vpn` routes NTNU's address space and DNS through
`login.ansatt.ntnu.no` (or `login.stud.ntnu.no` for students), so internal
services — Innsida, Idun, `*.hpc.ntnu.no`, lab machines, internal web apps —
behave as if you were on campus. Everything else keeps using your normal
connection.

```
laptop ──ssh+2FA──▶ login.ansatt.ntnu.no ──▶ 129.241.0.0/16 + 10.0.0.0/8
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
- An NTNU account with SSH access to `login.(ansatt|stud).ntnu.no`
- sshuttle from git master:

```bash
uv tool install --force git+https://github.com/sshuttle/sshuttle
```

## Usage

```bash
./nt-vpn              # start; keep the terminal open, Ctrl+C to stop
./nt-vpn --daemon     # run in the background
./nt-vpn --stop       # stop a running tunnel
./nt-vpn --help
```

Students:

```bash
NTNU_LOGIN=USER@login.stud.ntnu.no ./nt-vpn
```

Other overrides:

| Variable | Default | Meaning |
| --- | --- | --- |
| `NTNU_LOGIN` | `<you>@login.ansatt.ntnu.no` | SSH login host |
| `NTNU_DNS` | `129.241.0.200` | NTNU resolver (`.201` is the backup) |
| `SSHUTTLE_BIN` | `~/.local/bin/sshuttle`, else `PATH` | sshuttle executable |

Put it on your `PATH` with a symlink:

```bash
ln -s "$PWD/nt-vpn" ~/bin/nt-vpn
```

### The `sudo` trap

`sudo` ignores your shell `PATH` and uses `secure_path`, so `sudo sshuttle`
runs the distro binary even when a newer one is earlier in `PATH`. This script
always invokes sshuttle by full path (via `exec sudo "$SSHUTTLE" ...`), which
sidesteps that.

## Verify

```bash
curl -I https://innsida.ntnu.no                     # internal web
getent hosts some-internal-host.somedep.ntnu.no     # NTNU DNS
ssh some-host.somedep.ntnu.no                       # direct, no jumphost
```

Use `curl`/`ssh`, not `ping`: sshuttle only proxies TCP.

## Caveats

- **TCP only** — no ICMP (`ping`) or general UDP.
- **IPv4 only** — IPv6 can leak around the tunnel. If a service misbehaves,
  disable IPv6 while connected
  (`sudo sysctl -w net.ipv6.conf.all.disable_ipv6=1`).
- **Access equals what the login host can reach.** Services firewalled to
  actual VPN client ranges still need AnyConnect.
- If your login needs to be resilient to idle drops, add to `~/.ssh/config`:
  `ServerAliveInterval 30` and a `ControlMaster`/`ControlPersist` block to
  reuse one 2FA session.

## References

- NTNU IDUN docs (sshuttle section):
  <https://www.hpc.ntnu.no/idun/documentation/ai-coding-assistant-and-large-language-models-llms-on-idun/>
- NTNU address ranges:
  <https://ntnu.no/wiki/spaces/skyhigh/pages/112276004/External+networks>
- sshuttle docs: <https://sshuttle.readthedocs.io/>
