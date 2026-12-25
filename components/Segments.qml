import QtQuick

// A row of choices with one pill that springs between them.
Item {
  id: seg

  property var options: []                       // values
  property string value: ""
  property var labelOf: v => v
  property var toneOf: v => Theme.chip           // the pill's color on that value
  property int fontSize: 13
  signal picked(string value)

  readonly property real step: width / Math.max(1, options.length)
  readonly property int current: options.indexOf(value)

  height: 40

  Rectangle {
    anchors.fill: parent
    radius: height / 2
    color: Theme.ink(Theme.light ? 0.05 : 0.06)
  }
  Rectangle {
    visible: seg.current >= 0
    y: 2
    height: parent.height - 4
    width: seg.step - 4
    x: Math.max(0, seg.current) * seg.step + 2
    radius: height / 2
    color: seg.toneOf(seg.value)
    Behavior on x {
      enabled: !Theme.reduceMotion
      SpringAnimation { spring: Theme.snapSpring; damping: Theme.snapDamping; mass: Theme.mass; epsilon: 0.25 }
    }
    Behavior on color { ColorAnimation { duration: Theme.ms(220) } }
  }
  Repeater {
    model: seg.options
    delegate: Item {
      id: choice
      required property string modelData
      required property int index
      x: index * seg.step
      width: seg.step
      height: seg.height
      readonly property bool on: seg.current === index
      activeFocusOnTab: seg.enabled
      Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: height / 2
        color: "transparent"
        border.color: Theme.focusRing
        border.width: 2
        visible: choice.activeFocus
      }
      Label {
        anchors.centerIn: parent
        width: Math.min(implicitWidth, parent.width - 8)
        text: seg.labelOf(choice.modelData)
        font.pixelSize: seg.fontSize
        strong: choice.on
        color: !choice.on ? Theme.secondary : seg.toneOf(choice.modelData) === Theme.chip ? Theme.fg : Theme.onTint
      }
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: seg.picked(choice.modelData)
      }
      Keys.onPressed: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) { seg.picked(choice.modelData); event.accepted = true }
      }
      Accessible.role: Accessible.RadioButton
      Accessible.name: seg.labelOf(choice.modelData)
      Accessible.checked: on
      Accessible.onPressAction: seg.picked(choice.modelData)
    }
  }
}
