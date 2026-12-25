import QtQuick

// Colors to give a lamp. The current one wears a ring.
Row {
  id: row

  property string value: ""
  property var colors: ["#ffffff", "#ff3b30", "#ff9500", "#ffd60a", "#34c759", "#00c7be", "#0a84ff", "#5e5ce6", "#bf5af2", "#ff2d92"]
  signal picked(string color)

  spacing: 8
  Repeater {
    model: row.colors
    delegate: Rectangle {
      id: dot
      required property string modelData
      readonly property bool on: row.value.toLowerCase() === modelData
      width: 28; height: 28; radius: 14
      color: "transparent"
      border.width: on || activeFocus ? 2 : 0
      border.color: activeFocus ? Theme.focusRing : Theme.fg
      activeFocusOnTab: true
      Rectangle {
        anchors.centerIn: parent
        width: 20; height: 20; radius: 10
        color: dot.modelData
        border.width: 1
        border.color: Theme.hairline
        scale: area.containsMouse ? 1.12 : 1
        Behavior on scale { NumberAnimation { duration: Theme.ms(120) } }
      }
      MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: row.picked(dot.modelData) }
      Keys.onPressed: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) { row.picked(modelData); event.accepted = true }
      }
      Accessible.role: Accessible.RadioButton
      Accessible.name: modelData
      Accessible.checked: on
      Accessible.onPressAction: row.picked(modelData)
    }
  }
}
