import QtQuick

// A keyboard as it really is: keys at their places, in key units
// ({ id, x, y, w, h, label } and, on split boards, a turn r around rx, ry).
Item {
  id: grid

  property var keys: []
  property string current: ""
  property var paintOf: id => ""      // a key's own color, or ""
  signal picked(string id)

  // The drawn extent, turned keys included.
  readonly property var extent: {
    var x0 = 0, y0 = 0, x1 = 1, y1 = 1
    keys.forEach(k => {
      var a = (k.r || 0) * Math.PI / 180, ox = k.rx || 0, oy = k.ry || 0
      ;[[k.x, k.y], [k.x + k.w, k.y], [k.x, k.y + k.h], [k.x + k.w, k.y + k.h]].forEach(p => {
        var dx = p[0] - ox, dy = p[1] - oy
        var x = a ? ox + dx * Math.cos(a) - dy * Math.sin(a) : p[0], y = a ? oy + dx * Math.sin(a) + dy * Math.cos(a) : p[1]
        x0 = Math.min(x0, x); y0 = Math.min(y0, y); x1 = Math.max(x1, x); y1 = Math.max(y1, y)
      })
    })
    return { x: x0, y: y0, w: x1 - x0, h: y1 - y0 }
  }
  readonly property real unit: Math.min(44, width / extent.w)
  height: extent.h * unit

  Repeater {
    model: grid.keys
    delegate: Rectangle {
      id: key
      required property var modelData
      readonly property string keyId: String(modelData.id)
      readonly property string paint: grid.paintOf(keyId) || ""
      readonly property bool on: grid.current === keyId
      x: (modelData.x - grid.extent.x) * grid.unit + 1 + (grid.width - grid.extent.w * grid.unit) / 2
      y: (modelData.y - grid.extent.y) * grid.unit + 1
      width: modelData.w * grid.unit - 2
      height: modelData.h * grid.unit - 2
      radius: Math.min(6, height / 4)
      color: on ? Theme.blue : paint ? paint : area.containsMouse ? Theme.fillHover : Theme.fill
      activeFocusOnTab: true
      border.width: activeFocus ? 2 : 0
      border.color: Theme.focusRing
      transform: Rotation {
        angle: key.modelData.r || 0
        origin.x: ((key.modelData.rx || 0) - key.modelData.x) * grid.unit - 1
        origin.y: ((key.modelData.ry || 0) - key.modelData.y) * grid.unit - 1
      }
      Label {
        anchors.centerIn: parent
        width: parent.width - 2
        horizontalAlignment: Text.AlignHCenter
        text: key.modelData.label
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 6
        font.pixelSize: Math.max(7, Math.min(12, grid.unit * 0.36))
        // Readable on whatever the key is painted.
        color: key.on ? Theme.onTint : !key.paint ? Theme.fg
          : 0.3 * key.color.r + 0.59 * key.color.g + 0.11 * key.color.b > 0.6 ? "#000000" : "#ffffff"
      }
      MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: grid.picked(key.keyId) }
      Keys.onPressed: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) { grid.picked(keyId); event.accepted = true }
      }
      Accessible.role: Accessible.Button
      Accessible.name: modelData.label
      Accessible.onPressAction: grid.picked(keyId)
    }
  }
}
