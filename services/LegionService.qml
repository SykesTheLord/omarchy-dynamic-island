import QtQuick
import Quickshell
import Quickshell.Io

// Lenovo Legion laptops, through the Legion Control Center plugin
// (sykesthelord.legion): its engine is run as it is installed, so both show
// the same state and the plugin's own permissions apply. Read every 3 s while
// the page is open, never otherwise (reading wakes the NVIDIA GPU).
QtObject {
  id: legion

  property bool enabled: true
  property bool watching: false
  readonly property string engine: Quickshell.env("HOME") + "/.config/omarchy/plugins/sykesthelord.legion/scripts/legion_engine.py"
  property bool installed: false
  readonly property bool available: enabled && installed

  property var state: null       // the engine's JSON: system, power, fans, thermals, gpu, battery, input, lighting
  property string error: ""
  readonly property bool busy: _set.running

  property var _file: FileView {
    path: legion.engine
    printErrors: false
    onLoaded: legion.installed = true
    onLoadFailed: legion.installed = false
  }

  property var _read: Process {
    command: ["python3", "-B", legion.engine]
    stdout: StdioCollector { id: out }
    onExited: {
      // A change is on its way: what was read is already old.
      if (legion._set.running || legion._order.length) return
      try { var r = JSON.parse(out.text); if (r.power) legion.state = r } catch (e) { console.warn("dynamic-island: legion:", e) }
    }
  }
  function refresh() { if (available && !_read.running) _read.running = true }
  property var _poll: Timer { interval: 3000; repeat: true; triggeredOnStart: true; running: legion.available && legion.watching; onTriggered: legion.refresh() }

  // Changes in turn; of several to the same thing only the last counts.
  property var _waiting: ({})
  property var _order: []
  function set(args) {
    if (!available) return false
    if (!(args[0] in _waiting)) _order.push(args[0])
    _waiting[args[0]] = args.map(String)
    _next()
    return true
  }
  function _next() {
    if (_set.running || !_order.length) return
    var key = _order.shift()
    _set.command = ["python3", "-B", engine].concat(_waiting[key])
    delete _waiting[key]
    _set.running = true
  }
  property var _set: Process {
    stdout: StdioCollector { id: setOut }
    onExited: {
      try { var r = JSON.parse(setOut.text); legion.error = r.status === "error" ? String(r.message || "").slice(0, 160) : "" }
      catch (e) { legion.error = "The Legion engine failed" }
      Qt.callLater(() => { legion._next(); if (!legion._set.running) legion.refresh() })
    }
  }
}
