import QtQuick
import Quickshell
import Quickshell.Io

// WireGuard tunnels, through bin/dynamic-island-vpn: wg-quick profiles (the
// VPN plugin's folder), NetworkManager's WireGuard connections, and those
// something else brought up. Asked on start, when a network comes or goes
// (refresh()) and every 3 s while the page is open.
QtObject {
  id: vpn

  property bool enabled: true
  property string script: ""
  property bool watching: false

  property var tunnels: []       // { id, name, kind, active, rx, tx, endpoint, full, blocked, down, up }
  readonly property bool available: enabled && tunnels.length > 0
  readonly property var active: tunnels.filter(t => t.active)
  property string busy: ""       // the tunnel being switched
  property bool wanted: false    // and to what
  property string error: ""
  property string failed: ""     // the tunnel the error is about

  property double _at: 0
  property var _status: Process {
    command: [vpn.script, "status"]
    stdout: StdioCollector { id: out }
    onExited: code => {
      if (code !== 0) return
      try {
        var next = JSON.parse(out.text).tunnels, now = Date.now(), dt = (now - vpn._at) / 1000
        next.forEach(t => {
          var before = vpn.tunnels.find(x => x.id === t.id && x.active)
          var known = before && t.active && dt > 0.5 && dt < 10
          t.down = known ? Math.max(0, t.rx - before.rx) / dt : 0
          t.up = known ? Math.max(0, t.tx - before.tx) / dt : 0
        })
        vpn._at = now
        vpn.tunnels = next
      } catch (e) { console.warn("dynamic-island: vpn status:", e) }
    }
  }
  function refresh() { if (enabled && script && !_status.running) _status.running = true }
  onEnabledChanged: refresh()
  onScriptChanged: refresh()
  Component.onCompleted: refresh()
  property var _poll: Timer { interval: 3000; repeat: true; triggeredOnStart: true; running: vpn.enabled && vpn.watching; onTriggered: vpn.refresh() }

  property var _switch: Process {
    stderr: StdioCollector { id: err }
    onExited: code => {
      vpn.error = code === 0 ? "" : err.text.trim().slice(0, 160) || "failed"
      if (vpn.error === "cancelled") vpn.error = ""
      vpn.failed = vpn.error ? vpn.busy : ""
      vpn.busy = ""
      vpn.refresh()
    }
  }
  function setActive(id, on) {
    var t = tunnels.find(x => x.id === id)
    if (!enabled || !t || t.kind === "other" || busy || _switch.running) return false
    if (on && t.blocked) { error = t.blocked; failed = id; return false }
    busy = id
    wanted = on
    error = ""
    failed = ""
    _switch.command = [script, on ? "up" : "down", id]
    _switch.running = true
    return true
  }
  // By name, for a key.
  function named(name) { return tunnels.find(t => t.name === name) || null }
}
