import QtQuick
import "../components"

// The machine at a glance: CPU, GPU, memory and network, side by side.
Row {
  id: strip

  property var island
  readonly property var state: island.usage.state
  readonly property real tileW: (width - spacing * 3) / 4
  spacing: 8

  component Tile: Rectangle {
    id: tile
    property string title: ""
    property string note: ""
    property real use: -1          // percent; below 0: not known
    default property alias content: extra.data
    width: strip.tileW
    height: 58
    radius: 14
    color: Theme.fill
    GlassSheen { visible: Theme.glass }
    Label {
      id: titleLabel
      x: 11; y: 8
      text: tile.title
      font.pixelSize: 11
      color: Theme.secondary
    }
    Label {
      anchors.left: titleLabel.right
      anchors.leftMargin: 6
      anchors.right: parent.right
      anchors.rightMargin: 11
      anchors.baseline: titleLabel.baseline
      horizontalAlignment: Text.AlignRight
      text: tile.note
      font.pixelSize: 10
      color: Theme.tertiary
    }
    Item { id: extra; anchors.fill: parent }
    Accessible.role: Accessible.StaticText
  }

  component Gauge: Tile {
    id: gauge
    readonly property color tone: use >= 90 ? Theme.red : use >= 70 ? Theme.orange : Theme.blue
    Accessible.name: title + " " + (use < 0 ? "–" : use + "%")
    Label {
      x: 11; y: 23
      text: gauge.use < 0 ? "–" : gauge.use + "%"
      font.pixelSize: 15
      strong: true
      tabular: true
    }
    Rectangle {
      x: 11; y: 46
      width: parent.width - 22; height: 4; radius: 2
      color: Theme.fillHover
      Rectangle {
        width: parent.width * Math.max(0, Math.min(100, gauge.use)) / 100
        height: parent.height; radius: 2
        color: gauge.tone
        Behavior on width { NumberAnimation { duration: Theme.ms(400); easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: Theme.ms(300) } }
      }
    }
  }

  Gauge { title: "CPU"; use: strip.state ? strip.state.cpu : -1 }
  Gauge {
    title: "GPU"
    note: strip.state && strip.state.gpu ? strip.state.gpu.name : ""
    use: strip.state && strip.state.gpu ? strip.state.gpu.use : -1
  }
  Gauge {
    title: "RAM"
    note: strip.state ? strip.island.usage.size(strip.state.ram.used) : ""
    use: strip.state ? strip.state.ram.use : -1
  }
  Tile {
    title: I18n.t("Ağ")
    readonly property string down: strip.state ? strip.island.usage.size(strip.state.net.down) + "/s" : "–"
    readonly property string up: strip.state ? strip.island.usage.size(strip.state.net.up) + "/s" : "–"
    Accessible.name: title + " ↓ " + down + " ↑ " + up
    Label { x: 11; y: 24; width: parent.width - 16; text: "↓ " + parent.parent.down; font.pixelSize: 11; tabular: true }
    Label { x: 11; y: 39; width: parent.width - 16; text: "↑ " + parent.parent.up; font.pixelSize: 11; tabular: true; color: Theme.secondary }
  }
}
