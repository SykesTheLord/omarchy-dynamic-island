"""bin/dynamic-island-agent-setup and bin/dynamic-island-runtime, in a
throwaway home: other people's hooks, plugins and permissions survive."""
import json
import os
import stat
import subprocess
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
