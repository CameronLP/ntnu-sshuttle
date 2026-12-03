# Architecture

`tbane` is a ~330-line Bash wrapper around
[sshuttle](https://sshuttle.readthedocs.io/). It exists to make one documented
NTNU workflow pleasant and repeatable:

1. SSH to an NTNU login host (2FA/password as required).
2. Let sshuttle forward `129.241.0.0/16`, `10.0.0.0/8` and DNS through it.
3. Remember who you are (`ansatt`/`stud`) and your username.

It does **not** implement tunnelling, DNS proxying, or firewall rules; those
belong to sshuttle. The wrapper's job is argument handling, persistence,
choosing the right sshuttle binary, and crossing the `sudo` boundary safely.

## Non-goals

- Replacing sshuttle, implementing a VPN, or supporting IPv6 routing.
- Storing NTNU credentials on disk by default (saving is disabled; see below).
- Managing NTNU's VPN service, credentials, or policy.
- Windows without WSL.

## Control flow

```
                 ┌──────────────────────────┐
  argv ─────────▶│ 1. parse args            │
                 │    config → env → flags  │
                 └────────────┬─────────────┘
                              ▼
                 ┌──────────────────────────┐
                 │ 2. resolve role + user   │──▶ login.ansatt|stud.ntnu.no
                 │    + profile → routes    │──▶ full/web/ssh/llm/custom
                 │    persist if flag used  │    ~/.config/tbane/config
                 └────────────┬─────────────┘
                              ▼
                 ┌──────────────────────────┐
                 │ 3. pick sshuttle         │──▶ $SSHUTTLE_BIN
                 │    (uv build first)      │    ~/.local/bin/sshuttle
                 └────────────┬─────────────┘    PATH
                              ▼
                 ┌──────────────────────────┐
                 │ 4. credentials optional  │──▶ Keychain / libsecret   
                 │    build askpass env     │    runtime pw file
                 └────────────┬─────────────┘
                              ▼
                 ┌──────────────────────────┐
                 │ 5. generate launcher     │──▶ ~/.config/tbane/run
                 │    (exports + exec)      │
                 └────────────┬─────────────┘
                              ▼
                 ┌──────────────────────────┐
                 │ 6. exec sudo launcher    │──▶ sshuttle --dns --to-ns ...
                 └──────────────────────────┘       ssh → login host
```

`--dry-run` stops after step 5 and prints the launcher path.

## Components

| Piece | Responsibility |
| --- | --- |
| Argument parser | Flags above; anything unknown is passed to sshuttle |
| Config store (`config`) | `ROLE`, `USER_NAME`, `PROFILE`, `ROUTES`, `EXCLUDE`; plain `KEY=VALUE` lines |
| Profile resolver | Maps profile name to routes + DNS choice; `llm`/`vscode` resolve `llm.hpc.ntnu.no` (and the login host) at runtime |
| Credential helpers | Keychain/libsecret store (no plain-text fallback), `password_lookup`, `password_clear` |
| Launcher generator | Writes `run` with exports, then `exec sshuttle ... "$@"` |
| sshuttle | Opens SSH, installs firewall rules, proxies TCP + DNS |

Functions live in one file on purpose: the whole program can be read in one
sitting, which is the main auditability argument for a tool that runs as root.

## Why a generated launcher instead of `sudo --preserve-env`

Three constraints collide:

1. The SSH connection is started by sshuttle, which runs as **root**.
2. `sudo` resets the environment by default. Preserving variables with
   `--preserve-env` requires `SETENV` rights or an `env_keep` entry, which not
   every sudoers policy grants.
3. `sudo` uses `secure_path`, so `sudo sshuttle` may run an old distro binary
   even when a newer one is first in the user's `PATH`.

The wrapper sidesteps all three by writing a 0700 launcher that sets exactly
the variables sshuttle needs and `exec`s sshuttle **by absolute path**. Only
the launcher path crosses the sudo boundary. The launcher contains paths, not
secrets.

## Why `SSH_ASKPASS`

sshuttle gives its `ssh` child no tty (stdin/stdout are pipes for the
multiplexing protocol), so ssh cannot prompt interactively. When a stored
password is used, the launcher sets:

```
SSH_ASKPASS=<generated helper>
SSH_ASKPASS_REQUIRE=force
TBANE_PW_FILE=<mode-600 runtime copy>
TBANE_PW_ONESHOT=1            # 0 for a front-end's --pw-file
```

The helper runs as root. It answers only prompts that look like a password
prompt (and not like a one-time code), from the runtime file; with
`TBANE_PW_ONESHOT=1` it deletes the copy after the first use. Every other
prompt (2FA code, host key, a retry after a rejected password) is asked on
`/dev/tty`, or fails when there is none. The keyring is **not**
queried from root: the runtime copy is produced in the user context before
`sudo`, avoiding the usual "root cannot open the user's session bus" problem.

> Front-ends (the GNOME app) use `--pw-file` instead: a session file they
> create per connection, handed to the same askpass machinery, never stored
> by the wrapper.

## Files and permissions

| Path | Mode | Contents |
| --- | --- | --- |
| `~/.config/tbane/config` | 600 | `ROLE`, `USER_NAME`, `PROFILE`, `ROUTES`, `EXCLUDE` |
| `~/.config/tbane/run` | 700 | exports + `exec sshuttle` (no secret) |
| `~/.config/tbane/askpass` | 700 | generated helper |
| `~/.config/tbane/password` | 600 | plain text from older versions; never read, deleted on save/forget |
| `$XDG_RUNTIME_DIR/tbane-$UID.pw` | 600 | runtime copy; deleted on first use, at `--stop` and at the next run |

`~/.config/tbane/` itself is 700.

## Security model

Assumptions:

- The invoking user is trusted and is the only local user with access to the
  config directory.
- Root is trusted (it must be: sshuttle installs firewall rules).
- The login host and sshuttle are trusted; the wrapper does not verify their
  behaviour.

Consequences:

- **No secret is stored by default**, and only ever in the OS keyring
  (macOS Keychain or libsecret); without one, `--save-password` refuses.
- A saved password is available to anything running as the user while the
  keyring is unlocked. Encrypting it under a root-only key would not change
  that: the user can usually `sudo`, and `tbane` itself is user-writable.
  A mode-600 runtime copy exists from connect until ssh's first password
  prompt.
- **2FA:** the helper answers only password prompts and never retries, so a
  one-time-code prompt never receives the password and a stale password
  cannot cause repeated failed logins.
- SSH agent forwarding is not enabled; only `SSH_AUTH_SOCK` is passed to the
  root launcher so key-based login can still work.

## Failure behaviour

| Situation | Behaviour |
| --- | --- |
| sshuttle missing | Clear install hint, exit 1 |
| Unknown role | `die` with allowed values, exit 1 |
| `--save-password` without a keyring | Refuses, exit 1, does not connect |
| Saved password rejected | Next prompt goes to the terminal; no retry with the saved one |
| sshuttle crashes later | Process exits; wrapper already `exec`ed, no retry |
| Old sshuttle with `--dns` bug | Documented in README; prefer git-master build |

## Design decisions (ADR-lite)

| # | Decision | Why |
| --- | --- | --- |
| D1 | Prefer the uv-installed git-master sshuttle | Released versions kill the tunnel on an undeliverable DNS reply (sshuttle#1273) |
| D2 | Wrapper, not a fork of sshuttle | Upstream keeps the hard parts; this stays auditable |
| D3 | Route `129.241.0.0/16` + `10.0.0.0/8` | NTNU's own guidance: covers the majority |
| D4 | Persist role and username | One-time setup; safe to store, no secrets |
| D5 | Password saving via the OS keyring only, opt-in | Convenience without plain text on disk; askpass answers password prompts only, so 2FA keeps working |
| D6 | GPL-3.0-or-later | Keep improvements open for the university community |
| D7 | One-file Bash, no build step | Trivial install and review; no runtime deps beyond sshuttle |
| D8 | Destination-based profiles, not per-process routing | sshuttle matches destinations; per-app routing needs cgroups/proxies and adds failure modes; profiles cover the real workflows |
