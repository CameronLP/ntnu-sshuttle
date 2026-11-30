# Contributing

Thanks for wanting to improve this. It is deliberately small, so the bar is
"keep it readable" rather than "follow a process".

## Ground rules

- **License:** contributions are accepted under
  [GPL-3.0-or-later](LICENSE). By submitting a PR you agree to license your
  changes under the same terms. No CLA.
- **Scope:** this is a wrapper. Tunnelling features belong upstream in
  sshuttle; UX, safety and docs belong here.
- **One concern per PR**, with a short description of the problem and the
  approach.

## Before opening a PR

```bash
bash -n ntnu-vpn
shellcheck ntnu-vpn          # if installed
./ntnu-vpn --help
./ntnu-vpn --dry-run
```

- Update `CHANGELOG.md` under `[Unreleased]`.
- Update the docs that describe the behaviour you changed:
  - user-visible flags → `README.md`
  - internal flow / security → `docs/ARCHITECTURE.md`
  - tests or release steps → `docs/DEVELOPMENT.md`
  - planned-but-not-done → `docs/ROADMAP.md`

## Reporting bugs

Include:

- what you ran and the **full** output (redact usernames/hosts if needed),
- `ntnu-vpn --dry-run` output,
- `~/.local/bin/sshuttle --version` (or `sshuttle --version`),
- `cat ~/.config/ntnu-vpn/run` if the failure is inside sshuttle,
- OS and `ssh -V`.

Never paste your password, API keys, or the contents of
`~/.config/ntnu-vpn/password`.

## Style

Match the file: Bash with `set -euo pipefail`, quoted expansions, `die` for
errors, `printf '%q'` for generated launcher content. No new runtime
dependencies without a fallback and a roadmap entry.
