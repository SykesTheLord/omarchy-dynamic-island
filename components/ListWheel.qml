import QtQuick

// The wheel, or two fingers on a touchpad, scrolls the list it is in and not
// the island's pages. Off while everything fits.
WheelHandler {
  property var list: parent
  property real step: 60       // pixels per wheel notch
  // Without this a touchpad is not listened to.
  acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
  enabled: !!list && list.contentHeight > list.height
  onWheel: event => {
    var top = list.originY || 0
    list.contentY = Math.max(top, Math.min(top + list.contentHeight - list.height, list.contentY - event.angleDelta.y / 120 * step))
  }
}
