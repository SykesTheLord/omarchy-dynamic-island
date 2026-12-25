import QtQuick
import Quickshell
import Quickshell.Io

// Shares on the local network (SMB, NFS, SFTP), found by the
// omarchy-share-discovery helper, which also lists them in Dolphin's sidebar.
// It scans on a systemd user timer; this reads what it found, switches it on
// and off, and opens a share. Nothing here runs without the helper.
QtObject {
  id: shares

  property bool enabled: true
  property bool watching: false         // the System page is open
  property string helper: ""
  readonly property bool available: enabled && helper !== ""

  property bool on: false
  property bool avahi: true
  property bool wsdd: true
  property double lastScan: 0           // seconds
  property var groups: []               // [{ host, address, shares: [{ url, label, root }] }]
  property int count: 0
  property string busy: ""              // "" | enable | disable | scan
  property bool failed: false

  property var _find: Process {
    running: shares.enabled
    command: ["sh", "-c", "h=\"$HOME/.local/bin/omarchy-share-discovery\"; [ -x \"$h\" ] || h=$(command -v omarchy-share-discovery) || exit 1; printf %s \"$h\""]
    stdout: StdioCollector { id: findOut }
    onExited: code => { shares.helper = code === 0 ? findOut.text : ""; shares.refresh() }
  }

  property var _status: Process {
    stdout: StdioCollector { id: statusOut }
    onExited: code => { if (code === 0) shares.parse(statusOut.text) }
  }
  function refresh() {
    if (!available || _status.running) return
    _status.command = [helper, "status", "--json"]
    _status.running = true
  }

  function labelOf(url, title) {
    var m = String(url).match(/^[a-z]+:\/\/[^/]+\/(.+?)\/?$/)
    if (!m) return title || url
    try { return decodeURIComponent(m[1]) } catch (e) { return m[1] }
  }
  function parse(text) {
    var raw
    try { raw = JSON.parse(text) } catch (e) { return }
    if (!raw) return
    on = raw.enabled === true
    avahi = raw.avahi === true
    wsdd = raw.wsdd === true
    lastScan = Number(raw.lastScan) || 0
    var list = Array.isArray(raw.shares) ? raw.shares : [], hosts = Array.isArray(raw.hosts) ? raw.hosts : []
    var by = {}, out = []
    list.forEach(s => {
      // Names come from the network: only the kinds the helper knows.
      if (!s || !/^(smb|nfs|sftp|webdavs?):\/\/[^/]/.test(String(s.url))) return
      var h = String(s.host || "?")
      if (!by["h:" + h]) {
        var seen = hosts.filter(x => x && x.name === h)[0]
        by["h:" + h] = { host: h, address: seen ? String(seen.address || "") : "", shares: [] }
        out.push(by["h:" + h])
      }
      // The host itself: it would not list its shares without signing in.
      var root = /^[a-z]+:\/\/[^/]+\/$/.test(s.url)
      by["h:" + h].shares.push({ url: String(s.url), label: root ? "" : labelOf(s.url, s.title), root: root })
    })
    count = out.reduce((n, g) => n + g.shares.length, 0)
    if (JSON.stringify(out) !== JSON.stringify(groups)) groups = out
  }

  property var _act: Process {
    onExited: code => { shares.busy = ""; shares.failed = code !== 0; shares.refresh() }
  }
  function act(what) {
    if (!available || busy) return false
    busy = what
    failed = false
    _act.command = [helper, what]
    _act.running = true
    return true
  }
  function toggle() { return act(on ? "disable" : "enable") }
  function rescan() { return on && act("scan") }
  function open(url) { Quickshell.execDetached([helper, "open", String(url)]) }

  onWatchingChanged: if (watching) refresh()
  property var _poll: Timer {
    interval: shares.busy ? 2000 : 10000
    repeat: true
    running: shares.available && shares.watching
    onTriggered: shares.refresh()
  }
}
