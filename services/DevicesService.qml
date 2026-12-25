import QtQuick
import Quickshell
import Quickshell.Io

// Mice, keyboards and headsets, through bin/dynamic-island-devices. Looked
// for on start and when the island opens, and every 20 s while the page is
// open. Questions to a device go one after another.
QtObject {
  id: svc

  property bool enabled: true
  property string pluginDir: ""
  property bool watching: false

  property var devices: []       // { id, kind, name, vendor, battery, rough, charging, access, grant, more, tool, error }
  property var tools: ({})
  readonly property bool available: enabled && devices.length > 0
  readonly property var closed: devices.filter(d => d.access === false)

  property string open: ""       // the device whose settings are out
  property var controls: []
  property bool hasKeymap: false
  property var keymap: null      // { protocol, layers, layer, keys, missing, palette }
  property var undo: null        // { layer, id, code }
  property bool loading: false
  property string error: ""
  property bool granting: false

  readonly property string script: pluginDir + "/bin/dynamic-island-devices"
  property double _at: 0

  property var _list: Process {
    command: [svc.script, "list"]
    stdout: StdioCollector { id: listOut }
    onExited: {
      try {
        var r = JSON.parse(listOut.text)
        svc._at = Date.now()
        svc.tools = r.tools
        svc.devices = r.devices
        if (svc.open && !r.devices.some(d => d.id === svc.open)) svc.show("")
      } catch (e) { console.warn("dynamic-island: devices:", e) }
    }
  }
  // Not while a device is being asked something else: they answer one at a time.
  function refresh() { if (enabled && pluginDir && !_list.running && !_ask.running) _list.running = true }
  function refreshIfOld() { if (Date.now() - _at > 30000) refresh() }
  onEnabledChanged: refresh()
  onPluginDirChanged: refresh()
  Component.onCompleted: refresh()
  property var _poll: Timer { interval: 20000; repeat: true; triggeredOnStart: true; running: svc.enabled && svc.watching; onTriggered: svc.refresh() }

  // ---- one question at a time; a newer one of the same kind replaces a waiting one
  property var _queue: []
  property var _now: null
  function ask(kind, args, done) {
    _queue = _queue.filter(q => q.kind !== kind).concat([{ kind: kind, args: args, done: done, open: open }])
    loading = true
    next()
  }
  function next() {
    if (_ask.running) return
    if (!_queue.length) { loading = false; return }
    _now = _queue[0]
    _queue = _queue.slice(1)
    _ask.command = [script].concat(_now.args)
    _ask.running = true
  }
  property var _ask: Process {
    stdout: StdioCollector { id: askOut }
    onExited: {
      var q = svc._now, r = {}
      try { r = JSON.parse(askOut.text) } catch (e) { r = { error: "could not read the device" } }
      if (q.open === svc.open) {
        svc.error = r.error || ""
        q.done(r)
      }
      Qt.callLater(svc.next)
    }
  }

  function show(id) {
    open = id
    controls = []; hasKeymap = false; keymap = null; undo = null; error = ""
    _queue = []
    if (id) ask("details", ["details", id], r => { controls = r.controls || []; hasKeymap = r.keymap === true; if (hasKeymap) loadLayer(0) })
  }
  function set(key, value) {
    controls = controls.map(c => c.key === key ? Object.assign({}, c, { value: typeof c.value === "number" ? Number(value) : typeof c.value === "boolean" ? value === "true" : value }) : c)
    ask("set " + key, ["set", open, key, String(value)], r => { if (r.error) reload() })
  }
  // What the device really has, after a change it refused.
  function reload() {
    ask("details", ["details", open], r => { var why = "" ; if (r.controls) controls = r.controls })
  }
  function loadLayer(layer) { ask("keymap", ["keymap", open, String(layer)], r => { if (!r.error) keymap = r }) }
  function remap(id, code, undoing) {
    var layer = keymap.layer, at = id.split(",")
    ask("remap " + id, ["remap", open, String(layer), at[0], at[1], String(code)], r => {
      if (r.error) return
      undo = undoing ? null : { layer: layer, id: id, code: r.before }
      if (keymap && keymap.layer === layer)
        keymap = Object.assign({}, keymap, { keys: keymap.keys.map(k => k.id === id ? Object.assign({}, k, { code: code, label: r.label }) : k) })
    })
  }
  function fetchLayout() { ask("layout", ["layout", open], r => { if (!r.error) loadLayer(0) }) }

  // Asks for the password once per device, in Omarchy's own dialog.
  property var _grant: Process {
    onExited: code => { svc.granting = false; if (code !== 0) svc.error = "grant"; svc.refresh() }
  }
  function grant() {
    if (granting || !closed.length) return
    granting = true
    error = ""
    _grant.command = ["pkexec", pluginDir + "/helpers/install-device-access.sh"].concat(closed.map(d => d.grant))
    _grant.running = true
  }
}
