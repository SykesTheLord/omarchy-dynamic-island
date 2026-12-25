"""The lid, bar and earbud helpers, in a throwaway home with stand-ins for
pkexec, hyprctl and omarchy: nothing on the machine is touched."""
import json
import os
import subprocess
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parent.parent
LID, BAR = root / "bin/dynamic-island-lid", root / "bin/dynamic-island-bar-setup"
ISLAND, PLUGIN = "io.github.sykesthelord.dynamic-island", "io.github.sykesthelord.lid-control"

subprocess.run(["python3", root / "bin/dynamic-island-nothing", "--self-test"], check=True, stdout=subprocess.DEVNULL)
for bad in (["x; reboot", "status", "15"], ["2C:BE:EB:00:00:01", "anc", "loud", "15"], ["2C:BE:EB:00:00:01", "status", "99"]):
    assert subprocess.run(["python3", root / "bin/dynamic-island-nothing", *bad], capture_output=True).returncode == 2, bad

with tempfile.TemporaryDirectory() as tmp:
    home, stubs, calls = Path(tmp) / "home", Path(tmp) / "bin", Path(tmp) / "calls"
    conf = home / ".config/omarchy"
    conf.mkdir(parents=True)
    stubs.mkdir()
    dropin = Path(tmp) / "lid.conf"

    def stub(name, body):
        (stubs / name).write_text(f'#!/bin/bash\necho "{name} $*" >>"{calls}"\n{body}\n')
        (stubs / name).chmod(0o755)

    # The root helper's own mapping, onto a file of ours.
    stub("pkexec", f'[[ -e {tmp}/refuse ]] && exit 126\ncase $2 in display-off) a=ignore ;; *) a=$2 ;; esac\nprintf "[Login]\\nHandleLidSwitch=%s\\n" "$a" >"{dropin}"')
    stub("omarchy-hw-laptop", "exit 0")
    # Hyprland with a Lua config: the old syntax is refused, with exit code 0.
    stub("hyprctl", f'''if [[ $1 == monitors ]]; then echo '[{{"name":"DP-1"}},{{"name":"eDP-2"}}]'
elif [[ $2 == hl.* && ! -e {tmp}/old ]] || [[ $2 == dpms && -e {tmp}/old ]]; then echo ok; else echo "error: syntax"; fi''')
    env = {"PATH": f"{stubs}:{os.environ['PATH']}", "HOME": str(home), "DYNAMIC_ISLAND_LID_DROPIN": str(dropin)}

    def lid(*args):
        return subprocess.run([LID, *args], env=env, capture_output=True, text=True)

    def mode():
        return lid("status").stdout.split("\n")[2]

    def said():
        out = calls.read_text().splitlines() if calls.exists() else []
        calls.unlink(missing_ok=True)
        return out

    # No drop-in: logind's own default. Without Lid Control the name is ours.
    assert lid("status").stdout.startswith("laptop\n") and mode() == "suspend"
    for m in ("display-off", "ignore", "lock", "suspend"):
        assert lid("set", m).returncode == 0 and mode() == m, m
    said()
    assert lid("set", "poweroff").returncode == 2 and not said()

    # With it, its entry changes and nothing else does; a symlink stays one.
    shell = {"bar": {"id": "yakumy.station", "layout": {"left": ["omarchy.menu", {"id": PLUGIN, "mode": "suspend"}], "center": []}},
             "plugins": [{"id": "hass"}, {"id": PLUGIN, "mode": "suspend", "x": 1}]}
    real = Path(tmp) / "dotfiles.json"
    real.write_text(json.dumps(shell))
    real.chmod(0o600)
    (conf / "shell.json").symlink_to(real)
    assert lid("set", "display-off").returncode == 0 and mode() == "display-off"
    shell["bar"]["layout"]["left"][1]["mode"] = shell["plugins"][1]["mode"] = "display-off"
    assert json.loads(real.read_text()) == shell
    assert (conf / "shell.json").is_symlink() and real.stat().st_mode & 0o777 == 0o600
    # Refused (no password given): nothing is saved.
    (Path(tmp) / "refuse").touch()
    assert lid("set", "lock").returncode != 0 and mode() == "display-off" and json.loads(real.read_text()) == shell
    said()

    # The built-in screen only, in whichever syntax Hyprland takes.
    assert lid("screen", "off").returncode == 0
    assert said()[-1] == 'hyprctl dispatch hl.dsp.dpms({ action = "off", monitor = "eDP-2" })'
    (Path(tmp) / "old").touch()
    assert lid("screen", "on").returncode == 0 and said()[-1] == "hyprctl dispatch dpms on eDP-2"
    stub("hyprctl", "[[ $1 == monitors ]] && echo '[{\"name\":\"DP-1\"}]'")
    assert lid("screen", "off").returncode != 0

    # Room for the island beside the bar's widgets, Station kept, and undone.
    (conf / "shell.json").unlink()
    layout = {"center": [{"id": "omarchy.clock"}, "omarchy.weather"], "centerEnd": [{"id": "x.y"}]}
    before = json.dumps({"bar": {"id": "yakumy.station", "layout": layout}})
    (conf / "shell.json").write_text(before)
    stub("omarchy", "")
    said()

    def bar(*args):
        return subprocess.run([BAR, *args], env=env, capture_output=True, text=True)

    r = bar("--beside")
    assert r.returncode == 0, r.stderr
    assert said() == [f"omarchy bar put {ISLAND} --section center", f"omarchy bar move {ISLAND} --section center",
                      "omarchy bar move omarchy.weather --section centerEnd --index 0",
                      "omarchy bar move omarchy.clock --section centerEnd --index 0"]
    (conf / "shell.json").write_text("{}")
    assert bar("--undo").returncode == 0 and (conf / "shell.json").read_text() == before
    assert not list(conf.glob("shell.json.bak*"))

    # In the theme's look the island takes over the bar's clock and its format,
    # wherever it stands; in its own look the clock stays.
    clock = {"id": "omarchy.clock", "format": "h:mm AP"}
    placed = {"center": [ISLAND], "centerEnd": [clock, "x.y"], "right": [{"id": "z"}]}
    shell = json.dumps({"bar": {"id": "yakumy.station", "layout": placed}, "keep": 1})
    for look in ("dark", "theme"):
        (conf / "shell.json").write_text(shell)
        (conf / "dynamic-island.json").write_text(json.dumps({"appearance": look}))
        assert bar("--beside").returncode == 0
        now = json.loads((conf / "shell.json").read_text())
        if look == "dark":
            assert now == json.loads(shell)
        else:
            assert now["keep"] == 1 and now["bar"]["layout"] == {
                "center": [{"id": ISLAND, "clockFormat": "h:mm AP"}], "centerEnd": ["x.y"], "right": [{"id": "z"}]}
        assert bar("--undo").returncode == 0 and (conf / "shell.json").read_text() == shell

print("helpers: lid modes, built-in screen, bar room and earbud arguments behave")
