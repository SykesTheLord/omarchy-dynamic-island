"""bin/dynamic-island-agent-setup and bin/dynamic-island-runtime, in a
throwaway home: other people's hooks, plugins and permissions survive."""
import importlib.machinery
import importlib.util
import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parent.parent
SETUP, RUNTIME = root / "bin/dynamic-island-agent-setup", root / "bin/dynamic-island-runtime"
HOOK = str(root / "bin/dynamic-island-hook")


def mode(p):
    return stat.S_IMODE(os.lstat(p).st_mode)


with tempfile.TemporaryDirectory() as tmp:
    home = Path(tmp)
    env = {"PATH": os.environ["PATH"], "HOME": tmp}

    def setup(*args):
        return subprocess.run([SETUP, *args], env=env, capture_output=True, text=True)

    # Hooks: shared groups, and look-alikes come back unchanged.
    other = {"type": "command", "command": "other-tool"}
    alike = {"type": "command", "command": "/opt/else/bin/dynamic-island-hook"}
    mine = {"type": "command", "command": HOOK}
    before = {"model": "x", "hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [other]}],
                                      "Stop": [{"hooks": [alike]}]}}
    shared = json.loads(json.dumps(before))
    shared["hooks"]["PreToolUse"][0]["hooks"].append(mine)
    for agent, rel in (("claude", ".claude/settings.json"), ("codex", ".codex/hooks.json"),
                       ("antigravity", ".gemini/config/hooks.json")):
        f = home / rel
        f.parent.mkdir(parents=True)
        for m in (0o600, 0o640):
            f.write_text(json.dumps(shared))
            f.chmod(m)
            assert setup(agent).returncode == 0 and setup(agent).returncode == 0
            now = json.loads(f.read_text())["hooks"]
            assert now["PreToolUse"][0] == {"matcher": "Bash", "hooks": [other]}, now
            assert json.dumps(now).count(HOOK) == len([e for e in now.values() if HOOK in json.dumps(e)])
            assert json.loads(setup("--status").stdout)[agent] is True
            assert setup("--remove", agent).returncode == 0
            assert json.loads(f.read_text()) == before, f.read_text()
            assert json.loads(setup("--status").stdout)[agent] is False
            assert mode(f) == m
            for b in f.parent.glob("*.bak.*"):
                assert mode(b) == m, oct(mode(b))
                b.unlink()
        assert [p.name for p in f.parent.iterdir()] == [f.name]

    # A plugin folder with a space in it: the command is quoted, recognised,
    # and replaces the bare one an older version left. Few backups are kept.
    spaced = home / "my plugins/bin"
    spaced.mkdir(parents=True)
    shutil.copy2(SETUP, spaced / SETUP.name)
    bare = str(spaced / "dynamic-island-hook")
    f = home / ".codex/hooks.json"
    f.write_text(json.dumps({"hooks": {"Stop": [{"hooks": [{"type": "command", "command": bare + " --agent codex"}]}]}}))

    def spaced_setup(*args):
        return subprocess.run([spaced / SETUP.name, *args], env=env, capture_output=True, text=True)

    for _ in range(5):
        assert spaced_setup("codex").returncode == 0
    now = json.loads(f.read_text())["hooks"]
    assert [h["command"] for e in now["Stop"] for h in e["hooks"]] == [f"'{bare}' --agent codex"], now
    assert json.loads(spaced_setup("--status").stdout)["codex"] is True
    assert len(list(f.parent.glob("*.bak.*"))) == 3
    assert spaced_setup("--remove", "codex").returncode == 0 and json.loads(f.read_text()) == {}

    # A new settings file is private; a symlinked one stays a symlink.
    f = home / ".claude/settings.json"
    f.unlink()
    setup("claude")
    assert mode(f) == 0o600
    f.rename(home / "dotfile.json")
    f.symlink_to(home / "dotfile.json")
    setup("--remove", "claude")
    assert f.is_symlink() and "hooks" not in json.loads(f.read_text())

    # Hooks in a shape we do not know are left alone.
    f.write_text('{"hooks": ["?"]}')
    assert setup("claude").returncode != 0 and f.read_text() == '{"hooks": ["?"]}'

    # Someone else changes the settings after they were read: theirs is kept,
    # ours is added to it. If it never holds still, the file is left alone.
    loader = importlib.machinery.SourceFileLoader("agent_setup", str(SETUP))
    sys.dont_write_bytecode = True
    mod = importlib.util.module_from_spec(importlib.util.spec_from_loader("agent_setup", loader))
    loader.exec_module(mod)
    f = home / "race/settings.json"
    f.parent.mkdir()
    mkstemp = mod.tempfile.mkstemp

    def meddle(times):
        """Another program saves the file while ours is being written."""
        left = [times]

        def fake(*args, **kwargs):
            if left[0]:
                left[0] -= 1
                f.write_text(json.dumps({"permissions": left[0], "hooks": {"Stop": [{"hooks": [other]}]}}))
            return mkstemp(*args, **kwargs)
        mod.tempfile.mkstemp = fake

    for exists in (True, False):
        for times in (1, 3):
            f.unlink(missing_ok=True)
            if exists:
                f.write_text('{"permissions": "old"}')
            meddle(times)
            mod.install_hooks(str(f), "claude", mod.CLAUDE_EVENTS)
            now = json.loads(f.read_text())
            assert now["permissions"] == 0 and {"hooks": [other]} in now["hooks"]["Stop"] and mod.has_ours(now), now
            assert len(list(f.parent.glob("*.bak.*"))) == 1
            meddle(0)
            mod.remove_hooks(str(f))
            assert json.loads(f.read_text()) == {"permissions": 0, "hooks": {"Stop": [{"hooks": [other]}]}}
            for b in f.parent.glob("*.bak.*"):
                b.unlink()
    meddle(99)
    try:
        mod.install_hooks(str(f), "claude", mod.CLAUDE_EVENTS)
        raise AssertionError("wrote over a changing file")
    except SystemExit:
        pass
    assert not mod.has_ours(json.loads(f.read_text())) and [p.name for p in f.parent.iterdir()] == [f.name]
    mod.tempfile.mkstemp = mkstemp

    # OpenCode: another plugin at the path is never replaced or removed.
    plug = home / ".config/opencode/plugins/dynamic-island.js"
    plug.parent.mkdir(parents=True)
    for theirs in ("file", "link"):
        if theirs == "file":
            plug.write_text("theirs")
        else:
            plug.symlink_to("/opt/dynamic-island/theirs.js")
        assert setup("opencode").returncode != 0
        setup("--remove", "opencode")
        assert os.path.lexists(plug) and json.loads(setup("--status").stdout)["opencode"] is False
        plug.unlink()
    assert setup("opencode").returncode == 0 and setup("opencode").returncode == 0
    assert json.loads(setup("--status").stdout)["opencode"] is True
    setup("--remove", "opencode")
    assert not os.path.lexists(plug)

    # Runtime directory: private or nothing.
    def runtime(base):
        r = subprocess.run([RUNTIME], env={**env, "XDG_RUNTIME_DIR": str(base)}, capture_output=True, text=True)
        return r.returncode, r.stdout.strip()

    run = home / "run"
    run.mkdir(mode=0o700)
    assert runtime(run) == (0, f"{run}/dynamic-island") and mode(run / "dynamic-island") == 0o700
    (run / "dynamic-island").chmod(0o755)
    assert runtime(run)[0] == 0 and mode(run / "dynamic-island") == 0o700
    (run / "dynamic-island").rmdir()
    (run / "dynamic-island").symlink_to(home)
    assert runtime(run) == (1, "")
    run.chmod(0o755)
    for bad in (run, "/tmp", "relative", home / "missing"):
        assert runtime(bad) == (1, ""), bad

print("setup: other hooks, plugins and permissions are kept; runtime directory is private or refused")
