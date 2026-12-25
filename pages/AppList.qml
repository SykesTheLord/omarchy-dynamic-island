import QtQuick
import "../components"

// The default apps (and any others picked with Edit, ShortcutPicker) as a
// list that scrolls: the app's own icon, its name, and what it is the default
// for. A click, or Enter on the keyboard, opens it; a small light marks an app
// with an open window.
ListView {
  id: apps

  property var island
  readonly property int rowH: 44
  // Half a row more than fits says there is more below.
  implicitHeight: count > 4 ? rowH * 4.5 : rowH * count
  model: island.shortcuts
  clip: true
  boundsBehavior: Flickable.StopAtBounds
  activeFocusOnTab: true
  keyNavigationEnabled: true
  currentIndex: 0
  highlightMoveDuration: Theme.ms(120)
  ListWheel { list: apps; step: apps.rowH }
  Keys.onReturnPressed: open(currentIndex)
  Keys.onEnterPressed: open(currentIndex)
  Keys.onSpacePressed: open(currentIndex)
  function open(i) { if (i >= 0 && i < count) island.runShortcut(island.shortcuts[i]) }
  Accessible.role: Accessible.List
  Accessible.name: I18n.t("Kısayollar")

  delegate: Rectangle {
    id: row
    required property var modelData
    required property int index
    width: apps.width
    height: apps.rowH
    radius: 12
    color: mouse.pressed ? Theme.fillPressed : mouse.containsMouse ? Theme.fillHover : "transparent"
    border.width: apps.activeFocus && apps.currentIndex === index ? 2 : 0
    border.color: Theme.focusRing
    Behavior on color { ColorAnimation { duration: Theme.ms(110) } }
    Icon {
      id: mark
      x: 12
      anchors.verticalCenter: parent.verticalCenter
      size: 26
      source: row.modelData.image || ""
      name: row.modelData.image ? "" : (row.modelData.icon || "arrow-up-right")
      color: row.modelData.tone ? row.modelData.tone : Theme.fg
    }
    Label {
      id: title
      anchors.left: mark.right
      anchors.leftMargin: 14
      anchors.verticalCenter: parent.verticalCenter
      width: Math.min(implicitWidth, row.width - 200)
      text: row.modelData.label || ""
      strong: true
    }
    Rectangle {
      anchors.left: title.right
      anchors.leftMargin: 8
      anchors.verticalCenter: parent.verticalCenter
      visible: apps.island.isOpen(row.modelData)
      width: 6; height: 6; radius: 3
      color: Theme.green
    }
    Label {
      anchors.right: parent.right
      anchors.rightMargin: 16
      anchors.verticalCenter: parent.verticalCenter
      width: Math.min(implicitWidth, 120)
      text: row.modelData.role && row.modelData.role !== row.modelData.label ? row.modelData.role : ""
      font.pixelSize: 12
      color: Theme.secondary
    }
    MouseArea {
      id: mouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: apps.open(row.index)
    }
    Accessible.role: Accessible.Button
    Accessible.name: row.modelData.label || I18n.t("Kısayol")
    Accessible.onPressAction: apps.open(row.index)
  }

  Rectangle {
    parent: apps
    visible: apps.contentHeight > apps.height
    anchors.right: parent.right
    width: 3; radius: 1.5
    height: Math.max(20, apps.height * apps.height / Math.max(1, apps.contentHeight))
    y: (apps.height - height) * Math.max(0, Math.min(1, (apps.contentY - apps.originY) / Math.max(1, apps.contentHeight - apps.height)))
    color: Theme.ink(0.28)
  }
}
