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

  property var tunnels: []       // { id, name, kind, active, route, rx, tx, endpoint, full, blocked, down, up }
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
        var answer = JSON.parse(out.text), next = answer.tunnels, now = Date.now(), dt = (now - vpn._at) / 1000
        next.forEach(t => {
          var before = vpn.tunnels.find(x => x.id === t.id && x.active)
          var known = before && t.active && dt > 0.5 && dt < 10
          t.down = known ? Math.max(0, t.rx - before.rx) / dt : 0
          t.up = known ? Math.max(0, t.tx - before.tx) / dt : 0
        })
        vpn._at = now
        vpn.tunnels = next
        vpn.folder = answer.folder
        vpn.key = next.filter(t => t.active).map(t => t.id).sort().join(" ") || "direct"
      } catch (e) { console.warn("dynamic-island: vpn status:", e) }
    }
  }
  function refresh() { if (enabled && script && !_status.running) _status.running = true }
  onEnabledChanged: refresh()
  onScriptChanged: refresh()
  Component.onCompleted: refresh()
  property var _poll: Timer { interval: 3000; repeat: true; triggeredOnStart: true; running: vpn.enabled && vpn.watching; onTriggered: vpn.refresh() }

  // ---- where the internet sees this computer, and how far away that is.
  // Looked up while the page is open, when a tunnel comes or goes and after
  // ten minutes; an answer that belongs to the connection before is dropped.
  property bool lookup: true     // the vpnLocation setting
  property string key: ""        // the tunnels that are up; "direct": none; "": not known yet
  property var where: null       // { ip, city, country, org }
  property var ping: null        // { ms, loss }
  property bool whereFailed: false
  readonly property bool locating: _where.running || _settle.running
  property double _whereAt: 0
  readonly property bool _whereWanted: enabled && lookup && watching && key !== "" && tunnels.length > 0
  function locate() { if (_whereWanted && !_where.running) { _where.asked = key; _where.running = true } }
  onKeyChanged: { where = null; ping = null; whereFailed = false; if (_whereWanted) _settle.restart() }
  on_WhereWantedChanged: if (_whereWanted && !_settle.running && (!where || Date.now() - _whereAt > 600000)) locate()
  // Routes take a moment to follow the tunnel.
  property var _settle: Timer { interval: 1200; onTriggered: vpn.locate() }
  property var _where: Process {
    property string asked: ""
    command: [vpn.script, "where"]
    stdout: StdioCollector { id: whereOut }
    onExited: code => {
      if (asked !== vpn.key) { vpn._settle.restart(); return }
      vpn.whereFailed = code !== 0
      if (code !== 0) return
      try { vpn.where = JSON.parse(whereOut.text); vpn._whereAt = Date.now() } catch (e) { vpn.whereFailed = true }
    }
  }
  property var _ping: Process {
    property string asked: ""
    command: [vpn.script, "ping"]
    stdout: StdioCollector { id: pingOut }
    onExited: code => { if (code === 0 && asked === vpn.key) try { vpn.ping = JSON.parse(pingOut.text) } catch (e) {} }
  }
  property var _pingEvery: Timer {
    interval: 10000
    repeat: true
    triggeredOnStart: true
    running: vpn._whereWanted && vpn.active.length > 0
    onTriggered: if (!vpn._ping.running) { vpn._ping.asked = vpn.key; vpn._ping.running = true }
  }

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
  property string folder: ""      // the profiles'
  function openFolder() { if (folder) Quickshell.execDetached(["sh", "-c", "mkdir -m 700 -p -- \"$1\" && exec xdg-open \"$1\"", "sh", folder]) }
  function copyAddress() { if (where) Quickshell.execDetached(["wl-copy", "--", where.ip]) }
  // By name, for a key.
  function named(name) { return tunnels.find(t => t.name === name) || null }
}
