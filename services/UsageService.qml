import QtQuick
import Quickshell.Io

// CPU, GPU, memory and network use for the Home page, from
// bin/dynamic-island-usage. Runs only while someone is looking.
QtObject {
  id: usage

  property string script: ""
  property bool watching: false
  // { cpu, gpu: { name, use } | null, ram: { use, used, total }, net: { down, up } }
  property var state: null

  property var _run: Process {
    running: usage.watching && usage.script !== ""
    command: ["python3", "-B", usage.script]
    stdout: SplitParser {
      onRead: line => { try { usage.state = JSON.parse(line) } catch (e) { console.warn("dynamic-island: usage:", e) } }
    }
  }

  // 1.2 MB: three figures at most, so a tile never jumps.
  function size(bytes) {
    var units = ["B", "KB", "MB", "GB", "TB"], i = 0
    while (bytes >= 1000 && i < units.length - 1) { bytes /= 1024; i++ }
    return (i > 0 && bytes < 10 ? bytes.toFixed(1) : Math.round(bytes)) + " " + units[i]
  }
}
