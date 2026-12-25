"""bin/dynamic-island-devices with pretend hardware: a VIA keyboard (protocol
12), an old one (9), a Vial one and a SteelSeries mouse. What they remember is
kept in the folder named by FAKE_DEVICES. Run it like the real script."""
import importlib.util
import json
import lzma
import os
import sys
from importlib.machinery import SourceFileLoader
from pathlib import Path

here = Path(__file__).resolve().parent
loader = SourceFileLoader("devices", os.environ.get("DEVICES_SCRIPT", str(here.parent / "bin/dynamic-island-devices")))
devices = importlib.util.module_from_spec(importlib.util.spec_from_loader("devices", loader))
sys.dont_write_bytecode = True
loader.exec_module(devices)

VIA = b"\x06\x60\xff\x09\x61"
NODES = {
    "new": dict(vid=0x3434, pid=0x0110, iface="01", name="Keychron Keychron Q2", desc=VIA, protocol=12),
    "old": dict(vid=0x1111, pid=0x0009, iface="01", name="Old Board", desc=VIA, protocol=9),
    "vial": dict(vid=0x2222, pid=0x0001, iface="01", name="Vial Split", desc=VIA, protocol=9),
    "mouse": dict(vid=0x1038, pid=0x1858, iface="03", name="SteelSeries SteelSeries Aerox 9 Wireless", desc=b"\x06\xc0\xff"),
    "locked": dict(vid=0x1038, pid=0x1838, iface="03", name="SteelSeries SteelSeries Aerox 3 Wireless", desc=b"\x06\xc0\xff"),
}
KLE = {"name": "Vial Split", "matrix": {"rows": 2, "cols": 3}, "layouts": {
    "labels": ["Split space"],
    "keymap": [["0,0", "0,1", {"x": 3}, "0,0\n\n\n0,1"], [{"w": 2}, "1,0\n\n\n0,0", {"x": 2, "w": 1}, "1,0\n\n\n0,1", "1,1\n\n\n0,1"],
               [{"r": 15, "rx": 4, "ry": 1}, "0,2"], [{"r": 0, "rx": 0, "ry": 0, "y": 3}, "0\n\n\n\n\n\n\n\n\ne"]]}}
PACKED = lzma.compress(json.dumps(KLE).encode())
ROWS, COLS, LAYERS = 8, 20, 4
box = Path(os.environ["FAKE_DEVICES"])


class Fake:
    def __init__(self, name):
        if name == "locked":
            raise PermissionError(name)
        self.name, self.out, self.file = name, [b"\x55" * 32], box / (name + ".json")
        self.cols = 3 if name == "vial" else 15 if name == "new" else COLS
        self.mem = json.loads(self.file.read_text()) if self.file.exists() else {"keys": {}, "light": 120}

    def close(self):
        self.file.write_text(json.dumps(self.mem))

    def read(self, timeout=0):
        return self.out.pop(0) if self.out else b""

    def code(self, at):
        return self.mem["keys"].get(str(at), 4 + at % 26 if at < 200 else 1)

    def write(self, data):
        d = bytearray(data)
        if self.name == "mouse":
            assert data == b"\xd2", data
            self.out.append(b"\xd2" + bytes([0x80 | 15]) + bytes(62))
            return
        assert len(d) == 32
        cmd, cols, rows = d[0], self.cols, 2 if self.name == "vial" else 5
        if cmd == 0x01:
            d[1:3] = NODES[self.name]["protocol"].to_bytes(2, "big")
        elif cmd == 0x11:
            d[1] = LAYERS
        elif cmd == 0x02 and d[1] == 2:
            d[2:6] = (1 if self.name == "vial" else 0).to_bytes(4, "big")
        elif cmd in (0x04, 0x05):
            at = d[1] * rows * cols + d[2] * cols + d[3]
            if cmd == 0x05:
                self.mem["keys"][str(at)] = d[4] << 8 | d[5]
            d[4:6] = self.code(at).to_bytes(2, "big")
        elif cmd == 0x12:
            start, n = (d[1] << 8 | d[2]) // 2, d[3]
            assert n <= 28
            d[4:4 + n] = b"".join(self.code(start + i).to_bytes(2, "big") for i in range(n // 2))
        elif cmd in (0x07, 0x08) and d[1] == 3 and d[2] == 1 and self.name == "new":
            if cmd == 0x07:
                self.mem["light"] = d[3]
            d[3] = self.mem["light"]
        elif cmd == 0x09 and self.name == "new":
            self.mem["saved"] = self.mem["light"]
        elif cmd == 0xFE and self.name == "vial":
            if d[1] == 1:
                d[0:4] = len(PACKED).to_bytes(4, "little")
            else:
                i = int.from_bytes(d[2:6], "little") * 32
                d = bytearray(PACKED[i:i + 32].ljust(32, b"\0"))
        elif cmd != 0xFE:
            d[0] = 0xFF
        self.out.append(bytes(d))


devices.hidraws = lambda: [{**n, "path": name} for name, n in NODES.items() if name in os.environ.get("FAKE_ONLY", "new old vial mouse locked").split()]
devices.open_hid = Fake
devices.POWER = box / "power"

if __name__ == "__main__":
    sys.exit(devices.main(sys.argv[1:]))
