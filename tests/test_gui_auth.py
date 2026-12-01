#!/usr/bin/env python3
"""Tests for tbane-gtk's authorization logic; no pkexec or display."""
import importlib.machinery
import importlib.util
import os
import sys
import tempfile

sys.dont_write_bytecode = True

GUI = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "gui", "tbane-gtk")
loader = importlib.machinery.SourceFileLoader("tbane_gtk", GUI)
gtk = importlib.util.module_from_spec(importlib.util.spec_from_loader("tbane_gtk", loader))
loader.exec_module(gtk)


class Runner:
    """Stands in for Window: records the command, replays a result."""
    def __init__(self, code):
        self.code = code

    def run_async(self, cmd, done):
        self.cmd = cmd
        done(self.code, "", "")


def auth_error(code):
    runner, got = Runner(code), []
    gtk.Window.run_privileged(runner, ["tbane", "--stop"], lambda *a: got.append(a))
    assert runner.cmd == ["pkexec", "tbane", "--stop"]
    assert len(got) == 1 and got[0][1] == code, got
    return got[0][0]


assert auth_error(0) is None
assert auth_error(99) is None  # tbane failed, auth was fine
assert "dismissed" in auth_error(126)
assert "not authorize" in auth_error(127)

with tempfile.TemporaryDirectory() as tmp:
    os.environ["XDG_RUNTIME_DIR"] = tmp
    stale = os.path.join(tmp, f"tbane-sudo-pw-{os.getuid()}-1.tmp")
    open(stale, "w").close()
    gtk.remove_stale_secrets()
    assert not os.path.exists(stale)

print("GUI auth tests passed")
