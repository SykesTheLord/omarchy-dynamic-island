import QtQuick

// A level from `from` to `to`. Follows `value`, except while it is held;
// picked() comes once, on letting go.
Item {
  id: slider

  property real value: 0
  property real from: 0
  property real to: 100
  property real step: 1
  property color tone: Theme.blue
  property string accessibleName: ""
  signal picked(real value)

  property real held: 0
  // Shows the choice until the device reports it (or does not).
  property bool waiting: false
  readonly property real shown: mouse.pressed || waiting ? held : Math.max(from, Math.min(to, value))
  readonly property real part: to > from ? (shown - from) / (to - from) : 0
  onValueChanged: waiting = false
  Timer { running: slider.waiting; interval: 4000; onTriggered: slider.waiting = false }

  height: 28
  opacity: enabled ? 1 : 0.4
  activeFocusOnTab: enabled

  function at(x) {
    var v = from + Math.max(0, Math.min(1, (x - 9) / Math.max(1, width - 18))) * (to - from)
    return Math.max(from, Math.min(to, from + Math.round((v - from) / step) * step))
  }
  function commit(v) { held = v; waiting = true; picked(v) }

  Rectangle {
    y: 11; width: parent.width; height: 6; radius: 3
    color: Theme.fillHover
    Rectangle { width: 9 + slider.part * (parent.width - 18); height: 6; radius: 3; color: slider.tone }
  }
  Rectangle {
    x: slider.part * (parent.width - 18); y: 5
    width: 18; height: 18; radius: 9
    color: Theme.fg
    border.width: slider.activeFocus ? 3 : 0
    border.color: Theme.focusRing
    scale: mouse.pressed ? 1.15 : 1
    Behavior on scale { NumberAnimation { duration: Theme.ms(120) } }
  }
  MouseArea {
    id: mouse
    anchors.fill: parent
    preventStealing: true
    cursorShape: Qt.PointingHandCursor
    onPressed: m => slider.held = slider.at(m.x)
    onPositionChanged: m => { if (pressed) slider.held = slider.at(m.x) }
    onReleased: slider.commit(slider.held)
  }
  Keys.onPressed: event => {
    var d = event.key === Qt.Key_Right || event.key === Qt.Key_Up ? 1 : event.key === Qt.Key_Left || event.key === Qt.Key_Down ? -1 : 0
    if (!d) return
    commit(Math.max(from, Math.min(to, shown + d * step)))
    event.accepted = true
  }
  Accessible.role: Accessible.Slider
  Accessible.name: accessibleName
  Accessible.onIncreaseAction: commit(Math.min(to, shown + step))
  Accessible.onDecreaseAction: commit(Math.max(from, shown - step))
}
