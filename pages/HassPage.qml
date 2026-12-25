import QtQuick
import "../components"

// Home Assistant: the favorites and rooms of the "hass" plugin, with its own
// service behind them (services/HomeAssistant.qml). A row switches, locks or
// runs its entity; one with more to set (a light, a thermostat, a player, a
// blind) opens onto the plugin's own controls, in the island's colors.
Page {
  id: page

  property var island
  readonly property var home: island.hass
  readonly property var service: home.service
  readonly property bool connected: home.phase === "connected"
  readonly property var tabs: service ? service.tabs : []
  readonly property int rows: service && service.rows ? service.rows.count : 0
  readonly property bool empty: rows === 0 || (!connected && !(service && service.hasDevices))
  property string open: ""              // the entity whose controls are out

  implicitHeight: col.implicitHeight + 10
  onShownChanged: if (!shown) open = ""

  // The plugin's controls are drawn for a bar: these are its colors here.
  QtObject {
    id: look
    readonly property color foreground: Theme.fg
    readonly property color barForeground: Theme.fg
    readonly property color background: Theme.bg
    readonly property color urgent: Theme.red
    readonly property string fontFamily: Theme.font
    readonly property bool vertical: false
    readonly property int barSize: 26
    readonly property string position: "top"
    function showTooltip(target, text) {}
    function hideTooltip(target) {}
    function registerClickTarget(target) {}
    function unregisterClickTarget(target) {}
    function requestPopout(owner) {}
    function releasePopout(owner) {}
  }

  Column {
    id: col
    width: parent.width
    spacing: 10

    // ---- header
    Item {
      width: parent.width
      height: 40
      Reveal { id: rvHead; trigger: page.shown; delay: 30 }
      transform: rvHead.move
      Column {
        anchors.left: parent.left
        anchors.leftMargin: 6
        anchors.right: actions.left
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        Label { width: parent.width; text: "Home Assistant"; font.pixelSize: 16; strong: true }
        Label {
          width: parent.width
          readonly property bool bad: page.home.failed || (page.home.error !== "" && !page.connected) || problem.running
          text: page.home.failed ? I18n.t("hass eklentisinin bu sürümü desteklenmiyor")
            : problem.running || (page.home.phase === "error" && page.home.error) ? page.home.error
            : page.connected ? (page.service.activitySummary || I18n.t("Bağlandı"))
            : page.home.error || I18n.t("Bağlanıyor…")
          font.pixelSize: 12
          color: bad ? Theme.red : Theme.secondary
        }
      }
      Row {
        id: actions
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        IslandButton {
          size: 36
          icon: "restart"
          accessibleName: I18n.t("Yenile")
          enabled2: !!page.service
          onClicked: page.connected ? page.service.refresh() : page.service.retryConnection()
        }
        IslandButton {
          size: 36
          icon: "settings"
          accessibleName: I18n.t("Home Assistant ayarları")
          onClicked: { page.home.openSettings(page.connected ? "entities" : "connection"); page.island.collapse() }
        }
      }
      // A command that failed says so for a moment; the rest of the time the
      // line sums up what is on.
      Timer { id: problem; interval: 4000 }
      Connections {
        target: page.home
        function onErrorChanged() { if (page.home.error) problem.restart(); else problem.stop() }
      }
    }

    // ---- favorites and rooms
    ListView {
      id: tabList
      visible: page.tabs.length > 1
      width: parent.width
      height: 32
      orientation: ListView.Horizontal
      boundsBehavior: Flickable.StopAtBounds
      spacing: 6
      clip: true
      model: page.tabs
      WheelHandler {
        enabled: tabList.contentWidth > tabList.width
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
          var d = event.angleDelta.y || event.angleDelta.x
          tabList.contentX = Math.max(0, Math.min(tabList.contentWidth - tabList.width, tabList.contentX - d / 120 * 60))
        }
      }
      delegate: IslandButton {
        required property var modelData
        size: 32
        fontSize: 13
        readonly property bool current: page.service && page.service.effectiveTab === modelData.id
        text: modelData.id === "favorites" ? I18n.t("Favoriler") : modelData.id === "other" ? I18n.t("Diğer") : modelData.title
        tint: current ? Theme.fg : Theme.secondary
        fillColor: current ? Theme.fillHover : Theme.fill
        onClicked: { page.open = ""; page.service.setActiveTab(modelData.id) }
      }
    }

    Label {
      width: parent.width
      height: 72
      visible: page.empty
      horizontalAlignment: Text.AlignHCenter
      text: page.connected ? I18n.t("Henüz favori yok: ayarlardan seç") : page.home.phase === "error" ? I18n.t("Home Assistant'a ulaşılamıyor") : I18n.t("Bağlanıyor…")
      font.pixelSize: 14
      color: Theme.tertiary
    }

    // ---- entities
    ListView {
      id: roomsList
      width: parent.width
      height: Math.min(contentHeight, 400)
      visible: !page.empty
      opacity: page.connected ? 1 : 0.5
      clip: contentHeight > height
      boundsBehavior: Flickable.StopAtBounds
      spacing: 6
      // Rows change height as they open: none is estimated.
      cacheBuffer: 4000
      model: page.service ? page.service.rows : null
      ListWheel { list: roomsList }

      delegate: Rectangle {
        id: row
        required property string entityId
        required property string name
        required property string subtitle
        required property string badge
        required property string icon
        required property string domain
        required property bool isOn
        required property bool pending
        required property string control      // toggle | lock | activate | none
        required property bool expandable
        required property bool available

        readonly property bool expanded: page.open === entityId && expandable && available
        // Re-read as nested attributes change.
        readonly property var entity: {
          if (!page.service) return null
          void page.service.stateRevision
          return page.service.entityFor(entityId) || null
        }
        function act() {
          if (!available || !page.service || !page.connected) return
          if (control === "none") { if (expandable) flip(); return }
          page.service.activateEntity(entityId)
          if (control === "activate") ran.restart()
        }
        function flip() { page.open = expanded ? "" : entityId }

        width: roomsList.width
        height: 52 + (more.active ? more.height + 16 : 0)
        radius: 18
        color: rowMouse.containsMouse && row.available ? Theme.fillHover : Theme.fill
        opacity: available ? 1 : 0.5
        activeFocusOnTab: available
        border.width: activeFocus ? 2 : 0
        border.color: Theme.focusRing
        Behavior on color { ColorAnimation { duration: Theme.ms(140) } }

        MouseArea {
          id: rowMouse
          width: parent.width
          height: 52
          hoverEnabled: true
          cursorShape: row.available && (row.expandable || row.control !== "none") ? Qt.PointingHandCursor : Qt.ArrowCursor
          onClicked: if (row.available) { if (row.expandable) row.flip(); else row.act() }
        }
        Keys.onPressed: event => {
          if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) { row.act(); event.accepted = true }
          else if ((event.key === Qt.Key_Right && !row.expanded || event.key === Qt.Key_Left && row.expanded) && row.expandable) { row.flip(); event.accepted = true }
        }
        Accessible.role: Accessible.ListItem
        Accessible.name: name + (subtitle ? ", " + subtitle : "")

        Label {
          id: glyph
          x: 14
          width: 24
          height: 52
          horizontalAlignment: Text.AlignHCenter
          elide: Text.ElideNone
          text: row.icon
          font.family: Theme.icons
          font.pixelSize: 19
          color: row.isOn ? (row.domain === "light" ? Theme.orange : Theme.fg) : Theme.secondary
        }
        Column {
          anchors.left: glyph.right
          anchors.leftMargin: 12
          anchors.right: side.left
          anchors.rightMargin: 10
          y: Math.round((52 - height) / 2)
          spacing: 1
          Label { width: parent.width; text: row.name; font.pixelSize: 14; strong: true }
          Label { width: parent.width; visible: text !== ""; text: row.subtitle; font.pixelSize: 12; color: Theme.secondary }
        }
        Row {
          id: side
          anchors.right: parent.right
          anchors.rightMargin: 12
          height: 52
          spacing: 10
          Label {
            anchors.verticalCenter: parent.verticalCenter
            visible: row.control === "none" && text !== ""
            text: row.badge
            font.pixelSize: 13
            strong: true
            color: Theme.secondary
          }
          Icon {
            anchors.verticalCenter: parent.verticalCenter
            visible: row.expandable
            name: "chevron-down"
            size: 16
            color: Theme.tertiary
            rotation: row.expanded ? 180 : 0
            Behavior on rotation { NumberAnimation { duration: Theme.ms(200); easing.type: Easing.OutCubic } }
          }
          IslandButton {
            anchors.verticalCenter: parent.verticalCenter
            visible: row.control === "activate"
            size: 32
            icon: ran.running ? "check" : "play"
            tint: ran.running ? Theme.green : Theme.fg
            enabled2: row.available && page.connected
            accessibleName: I18n.t("Çalıştır: %1").arg(row.name)
            onClicked: row.act()
          }
          Switch {
            anchors.verticalCenter: parent.verticalCenter
            visible: row.control === "toggle" || row.control === "lock"
            on: row.isOn
            busy: row.pending
            enabled2: row.available && page.connected
            accessibleName: row.name
            onToggled: row.act()
          }
        }
        Timer { id: ran; interval: 1400 }

        // The plugin's own controls (brightness and color, heating, volume,
        // blinds), made only while open.
        Loader {
          id: more
          readonly property var files: ({ light: "LightControls", media_player: "MediaControls", climate: "ClimateControls", cover: "CoverControls" })
          x: 16
          y: 54
          width: parent.width - 32
          height: item ? item.implicitHeight : 0
          active: row.expanded && files[row.domain] !== undefined && !!page.service
          onActiveChanged: if (active) load(); else setSource("")
          Component.onCompleted: if (active) load()
          function load() {
            setSource("file://" + page.home.folder + "/controls/" + files[row.domain] + ".qml",
              { hass: page.service, entityId: row.entityId, entity: row.entity, bar: look })
          }
          Binding { target: more.item; property: "entity"; value: row.entity; when: more.item !== null }
          Binding { target: more.item; property: "width"; value: more.width; when: more.item !== null }
        }
      }
    }
  }
}
