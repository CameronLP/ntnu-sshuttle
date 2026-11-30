#!/usr/bin/env python3
"""Quick test for the sudo fallback logic in tbane-gtk.

Uses dependency injection to avoid spawning real pkexec/sudo processes.
"""
import os
import sys
import tempfile

# Make the gui module importable
gui_dir = os.path.join(os.path.dirname(__file__), "..", "gui")
sys.path.insert(0, os.path.abspath(gui_dir))


def test_make_sudo_askpass():
    """_make_sudo_askpass creates secure temp files."""
    import tbane_gtk

    win = tbane_gtk.Window.__new__(tbane_gtk.Window)
    win.pw_path = "/dev/null"

    askpass, pw_file = win._make_sudo_askpass("my-secret-password")

    assert os.path.isfile(askpass), f"askpass script missing: {askpass}"
    assert os.stat(askpass).st_mode & 0o777 == 0o700, "askpass not 700"

    assert os.path.isfile(pw_file), f"pw file missing: {pw_file}"
    assert os.stat(pw_file).st_mode & 0o777 == 0o600, "pw file not 600"

    with open(pw_file) as f:
        assert f.read() == "my-secret-password", "pw file has wrong content"

    with open(askpass) as f:
        script = f.read()
    assert pw_file in script, "askpass script doesn't point to pw file"

    win._cleanup_sudo_askpass(askpass, pw_file)
    assert not os.path.exists(askpass), "askpass not cleaned up"
    assert not os.path.exists(pw_file), "pw file not cleaned up"
    print("  test_make_sudo_askpass … ok")


def test_run_privileged_pkexec_succeeds():
    """run_privileged: when pkexec succeeds, done is called and sudo fallback
    is NOT triggered."""
    import tbane_gtk

    calls = []

    def mock_run_async(cmd, done, **kwargs):
        assert cmd[0] == "pkexec"
        done(0, "success", "")

    def mock_offer_fallback(err, cmd, done):
        calls.append("fallback")

    win = tbane_gtk.Window.__new__(tbane_gtk.Window)
    win.run_async = mock_run_async
    win.offer_sudo_fallback = mock_offer_fallback

    def done(code, out, err):
        calls.append(("done", code, out, err))

    win.run_privileged(["tbane", "--stop"], done)
    assert calls == [("done", 0, "success", "")], f"unexpected calls: {calls}"
    print("  test_run_privileged_pkexec_succeeds … ok")


def test_run_privileged_pkexec_falls_back():
    """run_privileged: when pkexec fails, offer_sudo_fallback is triggered."""
    import tbane_gtk

    calls = []

    def mock_run_async(cmd, done, **kwargs):
        assert cmd[0] == "pkexec"
        done(126, "", "not authorized")  # pkexec auth denied

    def mock_offer_fallback(err, cmd, done):
        calls.append(("fallback", err, cmd))

    win = tbane_gtk.Window.__new__(tbane_gtk.Window)
    win.run_async = mock_run_async
    win.offer_sudo_fallback = mock_offer_fallback

    win.run_privileged(["tbane", "--daemon"], lambda *a: calls.append(("done",) + a))
    assert len(calls) == 1, f"expected 1 call, got {calls}"
    assert calls[0][0] == "fallback", f"expected fallback, got {calls}"
    assert "not authorized" in calls[0][1], f"error msg missing: {calls}"
    assert calls[0][2] == ["tbane", "--daemon"], f"wrong cmd: {calls}"
    print("  test_run_privileged_pkexec_falls_back … ok")


def test_run_async_passes_env():
    """run_async: env dict is merged into os.environ."""
    import tbane_gtk
    import threading

    collected = {}

    def capture_run(cmd, **kwargs):
        collected["env"] = kwargs.get("env")
        return 0

    # We can't easily mock subprocess.run while still using the real threading,
    # but we can at least verify the env parameter makes it to run_async.
    win = tbane_gtk.Window.__new__(tbane_gtk.Window)
    calls = []

    def mock_run_async(cmd, done, input_text=None, timeout=None, env=None):
        calls.append(("run_async", cmd, env))
        done(0, "", "")

    win.run_async = mock_run_async

    askpass = "/tmp/fake-askpass"
    pw_file = "/tmp/fake-pw"

    def done(code, out, err):
        pass

    # Directly test _run_sudo path
    win._run_sudo(["tbane", "--stop"], "secret", done)
    # Wait briefly for thread (or accept it finishes fast enough)
    import time
    time.sleep(0.1)

    assert len(calls) >= 1, f"run_async not called: {calls}"
    assert calls[0][1][0] == "sudo", f"expected sudo: {calls[0]}"
    assert calls[0][2] is not None, f"env missing: {calls[0]}"
    assert "SUDO_ASKPASS" in calls[0][2], f"SUDO_ASKPASS missing: {calls[0]}"
    assert calls[0][2]["SUDO_ASKPASS"].endswith(".sh"), f"bad askpass path: {calls[0]}"
    print("  test_run_async_passes_env … ok")


if __name__ == "__main__":
    # Rename module so import works (file has a hyphen in its name)
    import shutil

    src = os.path.join(gui_dir, "tbane-gtk")
    dst = os.path.join(gui_dir, "tbane_gtk.py")
    shutil.copy2(src, dst)
    try:
        import importlib

        import tbane_gtk

        importlib.reload(tbane_gtk)
        print("Running sudo fallback tests …")
        test_make_sudo_askpass()
        test_run_privileged_pkexec_succeeds()
        test_run_privileged_pkexec_falls_back()
        test_run_async_passes_env()
        print("\n4 tests passed")
    finally:
        os.unlink(dst)
