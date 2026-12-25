pragma Singleton
import QtQuick

// How much of each monitor's bar the island takes up right now, shared by the
// island (a service) and its bar widget (BarGap.qml), which live in the same
// engine.
QtObject {
  id: room

  property string screen: ""   // the monitor the island itself is on
  property var calendar: null  // BarGap's calendar toggle, while it is on the bar

  // Monitor name -> px covered, centred: the island with its side bubbles,
  // and the mini islands on the other monitors.
  property var extents: ({})
  function setExtent(name, px) {
    if (!name) return
    px = Math.max(0, Math.round(px))
    if ((extents[name] || 0) === px) return
    var next = {}
    for (var k in extents) next[k] = extents[k]
    if (px > 0) next[name] = px
    else delete next[name]
    extents = next
  }

  // Monitor name -> the BarGap on its bar, for the bar's text color, size and
  // clock format: an island following the theme is written like the bar.
  property var hosts: ({})
  function setHost(name, host) {
    if (!name || (hosts[name] || null) === host) return
    var next = {}
    for (var k in hosts) next[k] = hosts[k]
    if (host) next[name] = host
    else delete next[name]
    hosts = next
  }

  // Monitor name -> { mid, size }: where BarGap finds the bar's widgets, in px
  // from the top of the screen, and how thick the bar is there. A bar's layer
  // can be taller than the bar (Station's floats 8 px off the edge), so this
  // beats measuring the layer.
  property var bands: ({})
  function setBand(name, band) {
    if (!name) return
    var old = bands[name]
    if (!band ? !old : old && old.mid === band.mid && old.size === band.size) return
    var next = {}
    for (var k in bands) next[k] = bands[k]
    if (band) next[name] = band
    else delete next[name]
    bands = next
  }
}
