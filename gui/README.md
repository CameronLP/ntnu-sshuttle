# GNOME front-end

`gui/tbane-gtk` is a small [GTK4/libadwaita](https://gnome.pages.gitlab.org/libadwaita/)
app that drives the `tbane` CLI. It exists because the CLI is the single
source of truth: the GUI only starts/stops the tunnel, picks profile and
role, prompts for the password, and shows status.

```
┌─────────────────────────────┐
│ T-bane                    │
│                             │
│      (status page)          │
│                             │
│ Profile [ vscode      ▼ ]   │
│ Role    [ ansatt      ▼ ]   │
│ [ Connect ]  [ Disconnect ] │
└─────────────────────────────┘
```

## Requirements

- Linux with GTK4, libadwaita and PyGObject
  (Fedora: `sudo dnf install python3-gobject gtk4 libadwaita`)
- `pkexec` (polkit) — part of any desktop install
- `sudo` — fallback when pkexec authentication fails (e.g. no fingerprint sensor)
- the `tbane` script (found automatically: repo sibling, same dir, PATH)

## Run

```bash
gui/tbane-gtk            # from the repository
# or link it somewhere:
ln -s "$PWD/gui/tbane-gtk" ~/.local/bin/tbane-gtk
```

### Desktop entry (Activities / app grid)

The repo ships `io.github.cameronlp.tbane.desktop` and an SVG icon. To
install for your user (adjusting `Exec=` to the absolute path):

```bash
mkdir -p ~/.local/share/applications \
         ~/.local/share/icons/hicolor/scalable/apps \
         ~/.local/share/icons/hicolor/symbolic/apps
cp gui/io.github.cameronlp.tbane.svg ~/.local/share/icons/hicolor/scalable/apps/
cp gui/io.github.cameronlp.tbane-symbolic.svg ~/.local/share/icons/hicolor/symbolic/apps/
sed "s|^Exec=.*|Exec=$PWD/gui/tbane-gtk|" \
    gui/io.github.cameronlp.tbane.desktop \
    > ~/.local/share/applications/io.github.cameronlp.tbane.desktop
```

"T-bane" then shows up in GNOME Activities like any other app.

## How it works

1. **Connect** opens a password dialog. The password is written to
   `$XDG_RUNTIME_DIR/tbane-gtk-$UID.pw` (mode 600, tmpfs, gone at logout).
2. The app runs
   `pkexec tbane --profile P --role R --user U --pw-file <file> --daemon`.
   The **username** comes from the entry in the window (prefilled from the
   config), so the local and NTNU usernames need not match.
   - `pkexec` shows GNOME's native admin dialog (polkit), because sshuttle
     needs root for firewall rules. Under pkexec the CLI runs as root, so it
     reads `SUDO_USER` to relocate to *your* config and find *your*
     sshuttle — no root-owned copies of your settings are created.
   - If pkexec fails (fingerprint unavailable, dialog cancelled, etc.), the
     app falls back to `sudo -A` with a temporary `SUDO_ASKPASS` helper that
     asks for your computer password in a GNOME dialog.
   - `--pw-file` makes the CLI point `SSH_ASKPASS` at the session file for
     this run only — nothing is stored, unlike the disabled keyring saving.
   - `--daemon` backgrounds sshuttle; the app returns immediately.
3. **Status** is polled every two seconds (`pgrep` on the sshuttle process).
4. **Disconnect** runs `pkexec tbane --stop` (with the same sudo fallback) and
   deletes the session file.

## polkit policy (optional, recommended)

Install the bundled action so authorization is remembered briefly
(`auth_admin_keep`) instead of prompted on every click:

```bash
# 1. adjust exec.path in the policy file to your tbane location
# 2. install:
sudo cp gui/io.github.cameronlp.tbane.policy /usr/share/polkit-1/actions/
```

## Security notes

- The session password file lives on tmpfs under your runtime directory with
  mode 600, is deleted on disconnect, and is never copied anywhere else.
- `pkexec` runs a **user-writable** script as root. On a single-user laptop
  this is the same trust decision as `sudo tbane`, but on multi-user
  machines install the script to a root-owned path (e.g.
  `/usr/local/bin/tbane`) so other local users cannot swap it between the
  dialog and execution.
- The GUI never handles routes, firewall rules, or credentials beyond passing
  the one session file — everything else stays in the auditable CLI.

## Cross-platform status

| Platform | GUI | CLI |
| --- | --- | --- |
| Linux/GNOME | this app | full support |
| Linux/other DE | works (libadwaita look) | full support |
| macOS | not planned; the CLI works (sshuttle `pf` method) | works |
| Windows | not possible natively; WSL runs the CLI inside the VM | WSL only |

If macOS/Windows users want a GUI, the plan (docs/ROADMAP.md) is a thin
front-end against the same CLI, not a port of this app.
