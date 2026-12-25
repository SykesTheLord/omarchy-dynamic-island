import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import "../components"

// Nothing and CMF earbuds: the battery of each bud and the case, and noise
// control, over their own RFCOMM channel (bin/dynamic-island-nothing). Same
// shape as BudsService, so the Buds page shows whichever pair is connected.
// The buds are only asked when something needs the answer: as they connect,
// while the page is open, and after a change.
QtObject {
  id: buds

  property bool enabled: true
  property int channel: 15
  property string script: ""
  property bool watching: false         // the Buds page is open

  // ---- Bluetooth
  function supported(d) {
    var name = String(d && (d.deviceName || d.name) || "").trim()
    return /^2c:be:eb:/i.test(String(d && d.address || ""))
      || /^(nothing\s+)?ear(?:\s|\(|$)/i.test(name) || /^cmf\b.*\b(buds?|neckband)\b/i.test(name)
  }
  property var btDevice: null
  function scan() {
    var list = Bluetooth.devices ? Bluetooth.devices.values : []
    var found = null
    for (var i = 0; i < list.length; i++)
      if (list[i] && list[i].connected && supported(list[i])) { found = list[i]; break }
    btDevice = found
  }
  readonly property bool linked: enabled && !!btDevice && btDevice.connected
  readonly property string address: linked ? String(btDevice.address || "") : ""

  // ---- What the Buds page reads (see BudsService)
  readonly property bool available: linked || preview
  readonly property bool canFind: false
  readonly property bool canOpenApp: false
  readonly property bool finding: false
  readonly property string wearLeft: ""
  readonly property string wearRight: ""
  readonly property int ambient: -1
  readonly property int ambientMax: -1
  readonly property string waiting: ""
  property int batteryLeft: -1
  property int batteryRight: -1
  property int batteryCase: -1
  property string anc: ""               // off | transparency | high | mid | low | adaptive
  property string pendingAnc: ""        // shown at once, until the buds confirm
  property string error: ""
  readonly property string shownAnc: pendingAnc || anc
  readonly property string displayName: preview ? "Nothing Ear (2) (preview)"
    : btDevice ? String(btDevice.deviceName || btDevice.name || "Nothing Ear").trim() : "Nothing Ear"

  // The open-fit ones have no noise control; only the Ear (2) is known to
  // take the three strengths and the adaptive mode.
  readonly property bool full: /ear\s*\(?2\)?/i.test(displayName)
  readonly property var modes: /ear\s*\((stick|open)\)/i.test(displayName) ? []
    : full ? ["Off", "AmbientSound", "NoiseReduction", "Adaptive"] : ["Off", "AmbientSound", "NoiseReduction"]
  readonly property string shownMode: shownAnc === "off" ? "Off" : shownAnc === "transparency" ? "AmbientSound"
    : shownAnc === "adaptive" ? "Adaptive" : shownAnc ? "NoiseReduction" : ""
  readonly property var levels: full && shownMode === "NoiseReduction" ? ["low", "mid", "high"] : []
  readonly property string level: shownAnc
  property string lastLevel: "high"     // what "Noise cancel" goes back to

  function modeLabel(m) {
    return m === "Off" ? I18n.tc("Kapalı|noise") : m === "AmbientSound" ? I18n.t("Ortam sesi") : m === "NoiseReduction" ? I18n.t("Gürültü engelleme")
      : m === "Adaptive" ? I18n.t("Uyarlanabilir") : linked && !error ? I18n.t("Bağlandı") : "—"
  }
  function levelLabel(l) { return l === "low" ? I18n.t("Düşük") : l === "mid" ? I18n.t("Orta") : I18n.t("Yüksek") }

  // Preview with made-up values (dynamicisland budsPreview nothing).
  property bool preview: false
  onPreviewChanged: if (preview) { batteryLeft = 80; batteryRight = 72; batteryCase = 90; anc = "mid" }

  // ---- Reading
  property var _read: Process {
    property string asked: ""
    stdout: StdioCollector { id: readOut }
    stderr: StdioCollector { id: readErr }
    onExited: code => {
      if (asked !== buds.address) { if (buds.linked) buds.soon.restart(); return }
      if (code !== 0) { buds.fail(readErr.text); return }
      var p
      try { p = JSON.parse(readOut.text) } catch (e) { return }
      function lvl(v) { return typeof v === "number" && v >= 0 && v <= 100 ? v : -1 }
      buds.batteryLeft = lvl(p.left)
      buds.batteryRight = lvl(p.right)
      // Only reported while the case is open: keep what it last said.
      if (lvl(p.case) >= 0) buds.batteryCase = p.case
      if (!buds._set.running) { buds.anc = String(p.anc || ""); buds.pendingAnc = "" }
      if (["low", "mid", "high"].indexOf(buds.anc) !== -1) buds.lastLevel = buds.anc
      buds.error = ""
    }
  }
  function refresh() {
    if (!linked || preview || !script) return
    if (_read.running || _set.running) { soon.restart(); return }
    _read.asked = address
    _read.command = [script, address, "status", String(channel)]
    _read.running = true
  }
  function fail(text) {
    var line = String(text || "").trim().split("\n").pop()
    console.warn("dynamic-island: nothing buds:", line)
    error = I18n.t("Kulaklıklar yanıt vermiyor")
    pendingAnc = ""
  }

  // ---- Changing
  property var _set: Process {
    stderr: StdioCollector { id: setErr }
    onExited: code => { if (code !== 0) buds.fail(setErr.text); else buds.soon.restart() }
  }
  function setAnc(a) {
    if (preview) { anc = a; return }
    // One conversation with the buds at a time.
    if (!linked || a === shownAnc || _set.running || _read.running) return
    error = ""
    pendingAnc = a
    _set.command = [script, address, "anc", a, String(channel)]
    _set.running = true
  }
  function setMode(m) {
    setAnc(m === "Off" ? "off" : m === "AmbientSound" ? "transparency" : m === "Adaptive" ? "adaptive" : full ? lastLevel : "high")
  }
  function setLevel(l) { lastLevel = l; setAnc(l) }
  function setAmbient(n) {}
  function toggleFind() {}
  function openApp() {}

  property var soon: Timer { interval: 700; onTriggered: buds.refresh() }
  // The buds need a moment after connecting before they answer.
  property var first: Timer { interval: 2500; onTriggered: buds.refresh() }
  property var poll: Timer { interval: 30000; repeat: true; running: buds.linked && buds.watching; onTriggered: buds.refresh() }
  onWatchingChanged: if (watching) refresh()
  onAddressChanged: {
    batteryLeft = batteryRight = batteryCase = -1
    anc = pendingAnc = error = ""
    if (address) first.restart()
  }

  property var _scan: Instantiator {
    model: Bluetooth.devices
    delegate: QtObject {
      required property var modelData
      readonly property bool c: modelData.connected
      onCChanged: buds.scan()
      Component.onCompleted: buds.scan()
      Component.onDestruction: Qt.callLater(buds.scan)
    }
  }
}
