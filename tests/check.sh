#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Cameron L. Penne
#
# tests/check.sh — portable, unprivileged checks for tbane.
#
# Exercises the CLI through its --dry-run surface with an isolated config
# directory and a fake sshuttle binary: no sudo, no tunnels, no writes to
# the real config. Safe to run on Linux and macOS (bash 3.2 compatible).
#
# DNS-dependent profiles (llm, vscode) are skipped automatically when the
# host cannot resolve llm.hpc.ntnu.no.
set -u

here=$(cd "$(dirname "$0")" && pwd)
CLI=$here/../tbane

tmp=$(mktemp -d "${TMPDIR:-/tmp}/ntnu-check.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT

export XDG_CONFIG_HOME=$tmp/config-home
export XDG_RUNTIME_DIR=$tmp/runtime
export SSHUTTLE_BIN=$tmp/fake-sshuttle
# Never touch the real Keychain/keyring from tests.
export TBANE_KEYRING=none
mkdir -p "$XDG_CONFIG_HOME" "$XDG_RUNTIME_DIR"

printf '#!/bin/sh\nexit 0\n' >"$SSHUTTLE_BIN"
chmod +x "$SSHUTTLE_BIN"

pass=0
fail=0

ok() {
    pass=$((pass + 1))
    printf 'ok   %s\n' "$1"
}

bad() {
    fail=$((fail + 1))
    printf 'FAIL %s\n     %s\n' "$1" "$2"
}

# Run the CLI (dry-run unless told otherwise) and echo the generated runner.
runner_for() {
    "$CLI" --dry-run "$@" >/dev/null 2>&1
    cat "$XDG_CONFIG_HOME/tbane/run" 2>/dev/null
}

# expect_run <name> <substring> [args...]
expect_run() {
    local name=$1 want=$2
    shift 2
    local out
    out=$(runner_for "$@")
    if [[ $out == *"$want"* ]]; then
        ok "$name"
    else
        bad "$name" "runner does not contain '$want':
     $out"
    fi
}

# expect_absent <name> <substring> [args...]
expect_absent() {
    local name=$1 want=$2
    shift 2
    local out
    out=$(runner_for "$@")
    if [[ $out == *"$want"* ]]; then
        bad "$name" "runner unexpectedly contains '$want':
     $out"
    else
        ok "$name"
    fi
}

# expect_error <name> <substring> [args...]
# Always runs with --dry-run so a wrongly-accepted flag can never start a
# real tunnel.
expect_error() {
    local name=$1 want=$2
    shift 2
    local out status
    out=$("$CLI" --dry-run "$@" 2>&1)
    status=$?
    if [[ $status -ne 0 && $out == *"$want"* ]]; then
        ok "$name"
    else
        bad "$name" "expected nonzero exit with '$want', got status $status:
     $out"
    fi
}

# Rewrite the config to a clean default state.
reset_config() {
    mkdir -p "$XDG_CONFIG_HOME/tbane"
    printf 'ROLE=ansatt\nUSER_NAME=%s\nPROFILE=full\nROUTES=\nEXCLUDE=\n' \
        "${USER:-user}" >"$XDG_CONFIG_HOME/tbane/config"
}

# --- basics ---------------------------------------------------------------
if bash -n "$CLI" 2>/dev/null; then ok "bash syntax"; else bad "bash syntax" "bash -n failed"; fi

help_out=$("$CLI" --help 2>&1)
for flag in --profile --route --exclude --ansatt --stud --user --stop --dry-run; do
    if [[ $help_out == *"$flag"* ]]; then ok "help mentions $flag"; else bad "help mentions $flag" "not in --help output"; fi
done

# --- profiles -------------------------------------------------------------
expect_run "profile full routes + dns" "--dns --to-ns 129.241.0.200 129.241.0.0/16 10.0.0.0/8" --profile full
expect_run "profile web routes + dns" "--dns --to-ns 129.241.0.200 129.241.0.0/16" --profile web
expect_absent "profile web skips 10/8" "10.0.0.0/8" --profile web
expect_run "profile ssh routes" "129.241.0.0/16" --profile ssh
expect_absent "profile ssh skips dns" "--dns" --profile ssh

if "$CLI" --dry-run --profile llm >/dev/null 2>&1; then
    expect_run "profile llm is a /32" "/32" --profile llm
    expect_absent "profile llm skips dns" "--dns" --profile llm
    expect_run "profile vscode routes llm host" "129.241.121.18/32" --profile vscode
    vscode_runner=$(runner_for --profile vscode)
    n32=$(printf '%s' "$vscode_runner" | grep -o '/32' | wc -l | tr -d ' ')
    if [[ $n32 -ge 2 ]]; then ok "profile vscode routes two hosts"; else bad "profile vscode routes two hosts" "expected >= 2 /32 routes, got: $vscode_runner"; fi
else
    printf 'skip llm/vscode profiles (cannot resolve llm.hpc.ntnu.no)\n'
fi

expect_error "custom without routes fails" "needs at least one route" --profile custom
expect_run "custom uses given route" "10.1.2.0/24" --profile custom --route 10.1.2.0/24
expect_absent "custom excludes preset routes" "129.241.0.0/16" --profile custom --route 10.1.2.0/24

# --- routes and excludes ---------------------------------------------------
expect_run "extra route is added" "10.9.9.0/24" --profile ssh --route 10.9.9.0/24
expect_run "exclude is passed" "-x 192.168.1.0/24" --profile full --exclude 192.168.1.0/24
expect_error "invalid route rejected" "--route expects an IP/CIDR" --route not-an-ip
expect_error "invalid exclude rejected" "--exclude expects an IP/CIDR" --exclude 300.300.300.300/99
expect_error "unknown profile rejected" "unknown profile" --profile nope
expect_error "unknown role rejected" "--role expects" --role nope

# --- roles, users, login ---------------------------------------------------
reset_config
expect_run "role stud selects login.stud" "-r ${USER:-user}@login.stud.ntnu.no" --stud
expect_run "role ansatt selects login.ansatt" "login.ansatt.ntnu.no" --ansatt
expect_run "ssh is pinned to IPv4" "AddressFamily=inet"
expect_run "ssh has a connect timeout" "ConnectTimeout=15"
expect_run "ssh has keepalives" "ServerAliveInterval=30"
expect_run "user is used" "-r alice@login.ansatt.ntnu.no" --user alice
expect_error "bad user rejected" "--user expects a simple name" --user "bad user!"
out=$(TBANE_LOGIN=bob@host.example runner_for --profile full)
if [[ $out == *"bob@host.example"* ]]; then ok "TBANE_LOGIN env override"; else bad "TBANE_LOGIN env override" "$out"; fi

# --- persistence -----------------------------------------------------------
reset_config
"$CLI" --dry-run --profile web --user alice --stud >/dev/null 2>&1
cfg=$(cat "$XDG_CONFIG_HOME/tbane/config" 2>/dev/null)
for want in "PROFILE=web" "USER_NAME=alice" "ROLE=stud"; do
    if [[ $cfg == *"$want"* ]]; then ok "config persists $want"; else bad "config persists $want" "config: $cfg"; fi
done
rm -f "$XDG_CONFIG_HOME/tbane/config"
"$CLI" --dry-run --profile web >/dev/null 2>&1
if grep -qx 'USER_NAME=' "$XDG_CONFIG_HOME/tbane/config"; then ok "guessed username is not saved"; else bad "guessed username is not saved" "$(cat "$XDG_CONFIG_HOME/tbane/config")"; fi
out=$(TBANE_PROFILE=ssh runner_for)
if [[ $out != *"--dns"* ]]; then ok "TBANE_PROFILE env beats config"; else bad "TBANE_PROFILE env beats config" "$out"; fi
out=$(TBANE_USER=zed runner_for --profile full)
if [[ $out == *"-r zed@"* ]]; then ok "TBANE_USER env beats config"; else bad "TBANE_USER env beats config" "$out"; fi

# --- password handling ------------------------------------------------------
expect_error "save-password without keyring refuses" "no system keyring" --save-password
printf 'secret\n' >"$tmp/pw"
chmod 600 "$tmp/pw"
expect_error "missing pw-file rejected" "missing or empty" --pw-file "$tmp/nope.pw"
out=$(runner_for --profile ssh --pw-file "$tmp/pw")
if [[ $out == *"SSH_ASKPASS"* && $out == *"$tmp/pw"* ]]; then ok "pw-file wires askpass"; else bad "pw-file wires askpass" "$out"; fi
out=$(runner_for --profile ssh --no-password)
if [[ $out != *"SSH_ASKPASS"* ]]; then ok "no-password skips askpass"; else bad "no-password skips askpass" "$out"; fi
"$CLI" --forget-password >/dev/null 2>&1 && ok "forget-password runs" || bad "forget-password runs" "exited nonzero"
out=$(runner_for --profile ssh --pw-file "$tmp/pw")
if [[ $out == *"TBANE_PW_ONESHOT=0"* ]]; then ok "pw-file is not one-shot"; else bad "pw-file is not one-shot" "$out"; fi

# The askpass helper answers password prompts only, never a 2FA prompt.
askpass=$XDG_CONFIG_HOME/tbane/askpass
out=$(TBANE_PW_FILE=$tmp/pw "$askpass" "alice@login.ansatt.ntnu.no's password: " 2>/dev/null)
if [[ $out == secret ]]; then ok "askpass answers password prompt"; else bad "askpass answers password prompt" "got: $out"; fi
cp "$tmp/pw" "$tmp/once.pw"
TBANE_PW_FILE=$tmp/once.pw TBANE_PW_ONESHOT=1 "$askpass" "Password: " >/dev/null 2>&1
if [[ ! -e $tmp/once.pw ]]; then ok "askpass one-shot deletes the copy"; else bad "askpass one-shot deletes the copy" "file still there"; fi
# Without a terminal the helper must fail rather than leak the password.
if ! (exec 3<>/dev/tty) 2>/dev/null; then
    for prompt in "One-time password: " "Verification code: " "Enter OTP: "; do
        out=$(TBANE_PW_FILE=$tmp/pw "$askpass" "$prompt" 2>/dev/null)
        if [[ $out != *secret* ]]; then ok "askpass withholds password from '$prompt'"; else bad "askpass withholds password from '$prompt'" "got: $out"; fi
    done
else
    printf 'skip askpass 2FA checks (a terminal is attached)\n'
fi

# --- version / status / pidfile --------------------------------------------
out=$("$CLI" --version 2>&1)
if [[ $out == "tbane "* ]]; then ok "--version prints name and number"; else bad "--version prints name and number" "got: $out"; fi
out=$("$CLI" --status 2>&1)
status=$?
if [[ $status -ne 0 && $out == *"DOWN"* ]]; then ok "--status reports DOWN when not running"; else bad "--status reports DOWN when not running" "status $status: $out"; fi
mkdir -p "$XDG_CONFIG_HOME/tbane"
echo $$ >"$XDG_CONFIG_HOME/tbane/tbane.pid"
out=$("$CLI" --status 2>&1)
if [[ $out == *"UP (pid $$,"* && -f $XDG_CONFIG_HOME/tbane/tbane.pid ]]; then ok "--status trusts a live pidfile"; else bad "--status trusts a live pidfile" "$out"; fi
rm -f "$XDG_CONFIG_HOME/tbane/tbane.pid"
out=$("$CLI" --dry-run --daemon --profile ssh 2>&1)
if [[ $out == *"--pidfile"* && $out == *"tbane.pid"* ]]; then ok "--daemon gets a pidfile"; else bad "--daemon gets a pidfile" "got: $out"; fi
out=$("$CLI" --dry-run --profile ssh 2>&1)
if [[ $out != *"--pidfile"* ]]; then ok "foreground gets no pidfile"; else bad "foreground gets no pidfile" "got: $out"; fi

# --- summary ---------------------------------------------------------------
printf -- '---\n%d passed, %d failed\n' "$pass" "$fail"
[[ $fail -eq 0 ]] || exit 1
