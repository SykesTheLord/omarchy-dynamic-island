import QtQuick
import "../components"

// Earbuds: battery of each bud and the case, the noise-control mode and the
// ambient level. The state and the controls come from island.buds: Galaxy Buds
// (services/BudsService.qml, GalaxyBudsClient over D-Bus) or Nothing and CMF
// (services/NothingBuds.qml).
Page {
  id: page

  property var island
  readonly property var buds: island.buds

  implicitHeight: col.implicitHeight + 12

  function wearText(s) {
    return s === "Wearing" ? I18n.t("Takılı") : s === "Idle" ? I18n.t("Çıkarıldı") : s === "Case" || s === "ClosedCase" ? I18n.t("Kutusunda") : ""
  }
  function tone(v) { return v < 0 ? Theme.tertiary : v <= 15 ? Theme.red : v <= 30 ? Theme.orange : Theme.green }

  component Cell: Column {
    id: cell
    property int value: -1
    property string caption: ""
    property string detail: ""
    width: 74
    spacing: 4
    Item {
      width: 50; height: 50
      anchors.horizontalCenter: parent.horizontalCenter
      opacity: cell.value < 0 ? 0.45 : 1
      ProgressRing {
        anchors.fill: parent
        thickness: 4
        progress: Math.max(0, cell.value) / 100
        color: page.tone(cell.value)
        Behavior on progress { NumberAnimation { duration: Theme.ms(500); easing.type: Easing.OutCubic } }
      }
      Label {
        anchors.centerIn: parent
        text: cell.value < 0 ? "–" : cell.value
        font.pixelSize: 13
        strong: true
        tabular: true
      }
    }
    Label {
      anchors.horizontalCenter: parent.horizontalCenter
      text: cell.caption
      font.pixelSize: 12
      color: Theme.secondary
    }
    Label {
      anchors.horizontalCenter: parent.horizontalCenter
      text: cell.detail
      visible: text !== ""
      font.pixelSize: 11
      color: Theme.tertiary
    }
    Accessible.role: Accessible.ProgressBar
    Accessible.name: caption + " " + (value < 0 ? "–" : value + "%")
  }

  Column {
    id: col
    width: parent.width
    spacing: 14

    // ---- header
    Item {
      width: parent.width
      height: 40

      Column {
        anchors.left: parent.left
        anchors.leftMargin: 6
        anchors.right: actions.left
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        Label {
          width: parent.width
          text: buds ? buds.displayName : "Galaxy Buds"
          font.pixelSize: 16
          strong: true
        }
        Label {
          width: parent.width
          text: !buds ? "" : buds.error ? buds.error
            : !buds.available ? buds.waiting
            : buds.finding ? I18n.t("Kulaklıklar çalıyor…")
            : buds.modeLabel(buds.shownMode)
          font.pixelSize: 12
          color: buds && buds.error ? Theme.red : buds && buds.finding ? Theme.orange : Theme.secondary
        }
      }

      Row {
        id: actions
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        IslandButton {
          size: 36
          icon: "bell"
          tint: buds && buds.finding ? Theme.orange : Theme.fg
          fillColor: buds && buds.finding ? Qt.rgba(1, 0.62, 0.04, 0.2) : Theme.fill
          accessibleName: buds && buds.finding ? I18n.t("Aramayı durdur") : I18n.t("Kulaklıklarımı bul")
          visible: !!buds && buds.canFind
          enabled2: !!buds && buds.available
          onClicked: buds.toggleFind()
        }
        IslandButton {
          size: 36
          visible: !!buds && buds.canOpenApp
          icon: "arrow-up-right"
          accessibleName: I18n.t("Galaxy Buds Client uygulamasını aç")
          onClicked: { buds.openApp(); island.collapse() }
        }
      }
    }

    // ---- battery
    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: 18
      Cell { caption: I18n.t("Sol"); value: buds ? buds.batteryLeft : -1; detail: buds ? page.wearText(buds.wearLeft) : "" }
      Cell { caption: I18n.t("Sağ"); value: buds ? buds.batteryRight : -1; detail: buds ? page.wearText(buds.wearRight) : "" }
      Cell { caption: I18n.t("Kutu"); value: buds ? buds.batteryCase : -1 }
    }

    // ---- noise control
    Segments {
      width: parent.width
      visible: options.length > 0
      opacity: buds && buds.available ? 1 : 0.4
      enabled: !!buds && buds.available
      options: buds ? buds.modes : []
      value: buds ? buds.shownMode : ""
      labelOf: m => page.buds ? page.buds.modeLabel(m) : m
      toneOf: m => m === "NoiseReduction" ? Theme.blue : m === "AmbientSound" ? Theme.green : m === "Adaptive" ? Theme.orange : Theme.chip
      onPicked: m => page.buds.setMode(m)
    }

    // ---- how strong (Nothing Ear (2))
    Segments {
      width: parent.width
      visible: options.length > 0
      options: buds && buds.levels ? buds.levels : []
      value: buds && buds.level ? buds.level : ""
      labelOf: l => page.buds && page.buds.levelLabel ? page.buds.levelLabel(l) : l
      toneOf: l => Theme.blue
      onPicked: l => page.buds.setLevel(l)
    }

    // ---- ambient level
    Item {
      width: parent.width
      height: 36
      visible: !!buds && buds.available && buds.shownMode === "AmbientSound" && buds.ambientMax > 0

      Label {
        anchors.left: parent.left
        anchors.leftMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        text: I18n.t("Ortam sesi düzeyi")
        font.pixelSize: 13
        color: Theme.secondary
      }
      Row {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10
        IslandButton {
          size: 32; icon: "minus"
          accessibleName: I18n.t("Ortam sesini azalt")
          enabled2: buds && buds.ambient > 0
          onClicked: buds.setAmbient(buds.ambient - 1)
        }
        Row {
          anchors.verticalCenter: parent.verticalCenter
          spacing: 5
          Repeater {
            model: buds ? buds.ambientMax + 1 : 0
            delegate: Rectangle {
              required property int index
              width: 18; height: 8; radius: 4
              color: page.buds && index <= page.buds.ambient ? Theme.green : Theme.fill
              Behavior on color { ColorAnimation { duration: Theme.ms(180) } }
            }
          }
        }
        IslandButton {
          size: 32; icon: "plus"
          accessibleName: I18n.t("Ortam sesini artır")
          enabled2: buds && buds.ambient < buds.ambientMax
          onClicked: buds.setAmbient(buds.ambient + 1)
        }
      }
    }
  }
}
