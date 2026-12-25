import QtQuick
import Quickshell
import qs.Commons
import qs.Ui
import "components"

// Optional bar widget: an empty space as wide as the island.
//
// The island floats over the middle of the bar, so whatever the bar shows
// there is covered when the island grows. With this in the bar's `center`
// section, Omarchy keeps the space centred under the island and the widgets
// in `centerBegin` and `centerEnd` sit against its edges: they slide out
// with the island's own spring, and back when it shrinks.
//
// It takes no room anywhere it would not line up with the island: in another
// section, on a bar that is not at the top, on a monitor without an island
// (the mini islands on the other monitors count too).
BarWidget {
  id: root
  moduleName: "io.github.sykesthelord.dynamic-island"

  readonly property var surface: QsWindow.window
  readonly property string screenName: surface && surface.screen ? surface.screen.name : ""
  readonly property real extent: BarRoom.extents[screenName] || 0
  readonly property bool central: fixedEdge === "center" && !vertical
    && (!bar || bar.position === undefined || bar.position === "top")
  readonly property bool lined: central && extent > 0

  implicitWidth: lined ? Math.round(extent + Style.space(8) * 2) : 0
  implicitHeight: lined ? Style.space(20) : 0

  // ---- how the bar writes: the island takes it over with the theme's look.
  readonly property color ink: bar && bar.barForeground !== undefined ? bar.barForeground : Color.bar.text
  readonly property int fontSize: Style.font.body
  // The bar clock's format, kept here when the island takes its place.
  readonly property string clockFormat: String(setting("clockFormat", ""))
  property string hostScreen: ""
  function reportHost() {
    var name = central ? screenName : ""
    if (hostScreen && hostScreen !== name && BarRoom.hosts[hostScreen] === root) BarRoom.setHost(hostScreen, null)
    hostScreen = name
    if (name) BarRoom.setHost(name, root)
  }
  onCentralChanged: reportHost()
  Component.onCompleted: reportHost()

  // ---- where the bar's widgets are, for the island to line up with them.
  property string bandScreen: ""
  function reportBand() {
    var name = central ? screenName : ""
    if (bandScreen && bandScreen !== name) BarRoom.setBand(bandScreen, null)
    bandScreen = name
    // Without room (the island is put away) the last one still holds.
    if (!name || !lined || height <= 0) return
    var mid = mapToItem(null, 0, height / 2).y
    if (mid > 0 && barSize > 0) BarRoom.setBand(name, { mid: Math.round(mid * 2) / 2, size: Math.round(barSize) })
  }
  // The bar places its widgets, and Station moves its bars, without telling:
  // looked at when something here changes and now and then.
  Timer { id: bandSoon; interval: 50; onTriggered: root.reportBand() }
  Timer { interval: 2000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.reportBand() }
  onLinedChanged: bandSoon.restart()
  onHeightChanged: bandSoon.restart()
  onYChanged: bandSoon.restart()
  onBarSizeChanged: bandSoon.restart()
  onScreenNameChanged: { bandSoon.restart(); reportHost() }

  // ---- Omarchy's calendar, under the island: with this widget on the bar
  // the bar clock is usually gone, so a right click on the island opens the
  // clock's own popup. The same open/close contract the clock gives the bar.
  readonly property var panel: panelLoader.item
  readonly property bool opened: panel ? panel.opened === true : false
  function open() { if (panel) panel.open() }
  function close() { if (panel) panel.close() }
  function togglePanel() { if (panel) panel.toggle() }
  readonly property bool popoutSwitchClosing: panel ? panel.popoutSwitchClosing === true : false
  function closeForPopoutSwitch() { if (panel) panel.closeForPopoutSwitch() }
  // No open-panel dot: it would sit under the island.
  readonly property real openPanelIndicatorWidth: 0
  readonly property real openPanelIndicatorHeight: 0

  readonly property bool hosting: lined && screenName === BarRoom.screen && !!panel
  onHostingChanged: {
    if (hosting) BarRoom.calendar = togglePanel
    else if (BarRoom.calendar === togglePanel) BarRoom.calendar = null
  }
  Component.onDestruction: {
    if (BarRoom.calendar === togglePanel) BarRoom.calendar = null
    if (bandScreen) BarRoom.setBand(bandScreen, null)
    if (hostScreen && BarRoom.hosts[hostScreen] === root) BarRoom.setHost(hostScreen, null)
  }

  Item {
    id: anchor
    anchors.centerIn: parent
    width: Math.min(parent.width, Style.space(130))
    height: parent.height
  }
  function injectPanel() {
    if (!panel) return
    if ("bar" in panel) panel.bar = root.bar
    if ("settings" in panel) panel.settings = ({ id: "omarchy.clock" })
    if ("anchorItem" in panel) panel.anchorItem = anchor
    if ("hostWidget" in panel) panel.hostWidget = root
  }
  onBarChanged: injectPanel()
  Loader {
    id: panelLoader
    active: root.lined
    visible: false
    source: "file://" + (Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy") + "/shell/plugins/panels/clock/Panel.qml"
    onLoaded: { root.injectPanel(); Qt.callLater(root.injectPanel) }
  }
}
