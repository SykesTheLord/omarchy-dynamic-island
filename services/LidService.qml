import QtQuick
import Quickshell
import Quickshell.Io

// What closing the laptop's lid does: suspend, lock and keep running,
// nothing, or only switch the built-in screen off. The first three are
// systemd-logind's HandleLidSwitch, written by a small root helper with a
// polkit rule of its own (helpers/, shared with the Lid Control plugin); for
// the last, logind is told to ignore the lid and the screen is switched here.
//
// With Lid Control installed as well, both show and set the same mode: its
// entry in shell.json (bin/dynamic-island-lid).
QtObject {
  id: lid

  property bool enabled: true
  property string pluginDir: ""
  readonly property string helper: "/usr/local/libexec/omarchy-lid-control-set"
  readonly property var modes: ["suspend", "lock", "ignore", "display-off"]

  property bool laptop: false
  property bool helperInstalled: false
  readonly property bool available: enabled && laptop
  property string mode: "suspend"
  property string pending: ""
  readonly property string shownMode: pending || mode
  property bool installing: false
  property string error: ""             // "" | "set" | "install"
  property bool closed: false

  // Reads the machine, the helper and the mode: three lines.
  property var _status: Process {
    command: [lid.pluginDir + "/bin/dynamic-island-lid", "status"]
    stdout: StdioCollector { id: statusOut }
    onExited: code => {
      if (code !== 0) return
      var l = statusOut.text.split("\n")
      lid.laptop = l[0] === "laptop"
      lid.helperInstalled = l[1] === "helper"
      if (lid.modes.indexOf(l[2]) !== -1 && !lid._set.running) { lid.mode = l[2]; lid.pending = "" }
    }
  }
  function refresh() { if (enabled && pluginDir && !_status.running) _status.running = true }
  onEnabledChanged: refresh()
  onPluginDirChanged: refresh()
  Component.onCompleted: refresh()

  property var _set: Process {
    onExited: code => {
      lid.error = code === 0 ? "" : "set"
      if (code !== 0) lid.pending = ""
      lid.refresh()
    }
  }
  function setMode(m) {
    if (modes.indexOf(m) === -1 || !available || !helperInstalled || _set.running) return false
    pending = m
    error = ""
    _set.command = [pluginDir + "/bin/dynamic-island-lid", "set", m]
    _set.running = true
    return true
  }

  // Asks for the password once, in Omarchy's own dialog.
  property var _install: Process {
    onExited: code => {
      lid.installing = false
      lid.error = code === 0 ? "" : "install"
      lid.refresh()
    }
  }
  function install() {
    if (installing || !available) return
    installing = true
    error = ""
    _install.command = ["pkexec", pluginDir + "/helpers/install-helper.sh"]
    _install.running = true
  }

  // ---- "display-off": the built-in screen follows the lid.
  readonly property bool following: available && helperInstalled && mode === "display-off"
  property bool screenOff: false
  property var _probe: Process {
    command: ["busctl", "--system", "get-property", "org.freedesktop.login1", "/org/freedesktop/login1",
      "org.freedesktop.login1.Manager", "LidClosed"]
    stdout: StdioCollector { id: probeOut }
    onExited: code => { if (code === 0) { lid.closed = probeOut.text.indexOf("true") !== -1; lid.follow() } }
  }
  // logind does not announce the lid, so it is asked, and only in this mode.
  property var _poll: Timer {
    interval: 1500; repeat: true; triggeredOnStart: true
    running: lid.following
    onTriggered: if (!lid._probe.running) lid._probe.running = true
  }
  property var _screen: Process {
    property bool off: false
    onExited: code => { if (code === 0) lid.screenOff = off; else console.warn("dynamic-island: could not switch the built-in screen") }
  }
  function follow() {
    var want = following && closed
    if (want === screenOff || _screen.running) return
    _screen.off = want
    _screen.command = [pluginDir + "/bin/dynamic-island-lid", "screen", want ? "off" : "on"]
    _screen.running = true
  }
  // Leaving the mode with the screen off has to bring it back.
  onFollowingChanged: follow()
  Component.onDestruction: if (screenOff) Quickshell.execDetached([pluginDir + "/bin/dynamic-island-lid", "screen", "on"])
}
