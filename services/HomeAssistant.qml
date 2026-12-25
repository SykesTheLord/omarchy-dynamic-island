import QtQuick
import Quickshell
import Quickshell.Io

// Home Assistant, through the "hass" plugin by Konrad Kruk
// (https://github.com/konradk/hass), when it is installed and set up.
//
// The plugin's own service does the work: this makes one from its folder. The
// shell hands a plugin's service only to Omarchy's own bar, so the plugin's
// bar widget is left without one on a replacement bar such as Station, and no
// other plugin may ask for it. A service made here reads the same settings and
// the same token from the keyring, so favorites and names are shared; it is a
// second connection to Home Assistant, opened when the page is first shown.
QtObject {
  id: home

  property bool enabled: true
  readonly property string folder: Quickshell.env("HOME") + "/.config/omarchy/plugins/hass"
  readonly property string settingsPath: Quickshell.env("HOME") + "/.config/omarchy/hass/config.json"

  property bool installed: false
  property bool configured: false
  readonly property bool available: enabled && installed && configured

  property var service: null            // the plugin's Service.qml
  property bool failed: false           // it did not load (a version we don't know)
  readonly property string phase: failed ? "error" : service ? service.phase : "idle"
  readonly property string error: service ? String(service.lastError || "") : ""

  property var _manifest: FileView {
    path: home.folder + "/manifest.json"
    printErrors: false
    onLoaded: { try { home.installed = JSON.parse(text()).id === "hass" } catch (e) { home.installed = false } }
    onLoadFailed: home.installed = false
  }
  property var _settings: FileView {
    path: home.settingsPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try { var c = JSON.parse(text()); home.configured = c.demoMode === true || String(c.baseUrl || "") !== "" }
      catch (e) { home.configured = false }
    }
    onLoadFailed: home.configured = false
  }

  function start() {
    if (service || failed || !available) return
    var c = Qt.createComponent("file://" + folder + "/Service.qml")
    var s = c.status === Component.Ready ? c.createObject(home) : null
    // What the page calls; a plugin without it is not one we can drive.
    if (!s || !s.rows || typeof s.activateEntity !== "function" || typeof s.setActiveTab !== "function") {
      console.warn("dynamic-island: could not use the hass plugin:", c.errorString())
      if (s) s.destroy()
      failed = true
      return
    }
    service = s
  }
  function stop() {
    if (!service) return
    var s = service
    service = null
    s.destroy()
  }
  onAvailableChanged: if (!available) stop()

  function openSettings(tab) {
    Quickshell.execDetached(["omarchy-shell", "-q", "shell", "summon", "hass", JSON.stringify({ tab: tab || "connection" })])
  }
}
