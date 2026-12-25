import QtQuick

// On/off, iOS style. It shows `on` and asks to change it with toggled().
Item {
  id: sw

  property bool on: false
  property bool busy: false
  property bool enabled2: true
  property string accessibleName: ""
  property color tone: Theme.green
  signal toggled()

  implicitWidth: 42
  implicitHeight: 26
  opacity: !enabled2 ? 0.35 : busy ? 0.6 : 1
  activeFocusOnTab: enabled2
  Behavior on opacity { NumberAnimation { duration: Theme.ms(140) } }

  function press() { if (enabled2 && !busy) toggled() }

  Rectangle {
    anchors.fill: parent
    radius: height / 2
    color: sw.on ? sw.tone : Theme.fillHover
    Behavior on color { ColorAnimation { duration: Theme.ms(180) } }
    Rectangle {
      y: 2
      x: sw.on ? parent.width - width - 2 : 2
      width: 22; height: 22; radius: 11
      color: "#ffffff"
      Behavior on x {
        enabled: !Theme.reduceMotion
        SpringAnimation { spring: Theme.snapSpring; damping: Theme.snapDamping; epsilon: 0.2 }
      }
    }
  }
  Rectangle {
    anchors.fill: parent
    anchors.margins: -3
    radius: height / 2
    color: "transparent"
    border.color: Theme.focusRing
    border.width: 2
    visible: sw.activeFocus
  }
  MouseArea {
    anchors.fill: parent
    anchors.margins: -6
    enabled: sw.enabled2
    cursorShape: Qt.PointingHandCursor
    onClicked: sw.press()
  }
  Keys.onPressed: event => {
    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) { sw.press(); event.accepted = true }
  }
  Accessible.role: Accessible.CheckBox
  Accessible.name: accessibleName
  Accessible.checkable: true
  Accessible.checked: on
  Accessible.onPressAction: sw.press()
}
