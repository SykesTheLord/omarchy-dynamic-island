import QtQuick

// A small choice in a row of them.
IslandButton {
  property bool on: false
  property color tone: Theme.blue
  size: 30
  fontSize: 12
  prominent: on
  tint: on ? tone : Theme.fg
  Accessible.checkable: true
  Accessible.checked: on
}
