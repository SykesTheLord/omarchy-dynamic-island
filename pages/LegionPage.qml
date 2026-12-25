import QtQuick
import "../components"

// Lenovo Legion: power modes and limits, charging, the keyboard's lights and
// the NVIDIA GPU (services/LegionService.qml).
Page {
  id: page

  property var island
  readonly property var svc: island.legion
  readonly property var d: svc.state || ({})
  readonly property var power: d.power || ({})
  readonly property var battery: d.battery || ({})
  readonly property var fans: d.fans || ({})
  readonly property var heat: d.thermals || ({})
  readonly property var gpu: d.gpu || ({})
  readonly property var input: d.input || ({})
  readonly property var light: d.lighting || ({})
  readonly property var hw: light.hardware || ({})
  readonly property bool colored: hw.available === true && light.model && (light.model.keyboard === "perkey" || light.model.keyboard === "4zone")
  readonly property bool perKey: hw.available === true && !!light.model && light.model.keyboard === "perkey"
  property string part: "power"
  property var painted: ({})

  implicitHeight: col.implicitHeight + 12
  onShownChanged: if (!shown) painted = ({})

  readonly property var words: ({
    power: I18n.t("Güç"), battery: I18n.t("Pil"), light: I18n.t("Işıklar"), gpu: "GPU",
    quiet: I18n.t("Sessiz"), balanced: I18n.t("Dengeli"), performance: I18n.t("Performans"), extreme: I18n.t("En yüksek"), custom: I18n.t("Özel"),
    rapid: I18n.t("Hızlı"), normal: I18n.t("Normal"), conservation: I18n.t("Koruma"),
    "static": I18n.t("Sabit"), smooth: I18n.t("Yumuşak"), "rainbow-wave": I18n.t("Gökkuşağı"), "screw-rainbow": I18n.t("Sarmal"),
    "color-change": I18n.t("Renk değişimi"), "color-pulse": I18n.t("Nabız"), "color-wave": I18n.t("Dalga"), rain: I18n.t("Yağmur"),
    ripple: I18n.t("Halka"), type: I18n.t("Yazarken"), all: I18n.t("Tümü"), keyboard: I18n.t("Klavye"), perimeter: I18n.t("Çerçeve"),
    arrows: I18n.t("Oklar"), numpad: I18n.t("Sayılar"), wasd: "WASD", fkeys: "F1–F12" })
  function word(id) { return words[id] || String(id) }
  function has(v) { return v !== undefined && v !== null }
  function degrees(v) { return has(v) ? Math.round(v) + "°" : "–" }

  component Line: Item {
    id: line
    property string title: ""
    property string detail: ""
    default property alias actions: slot.data
    width: parent ? parent.width : 0
    height: 38
    Column {
      anchors.left: parent.left
      anchors.leftMargin: 6
      anchors.right: slot.left
      anchors.rightMargin: 10
      anchors.verticalCenter: parent.verticalCenter
      Label { width: parent.width; text: line.title; font.pixelSize: 14 }
      Label { width: parent.width; visible: text !== ""; text: line.detail; font.pixelSize: 12; color: Theme.secondary }
    }
    Row { id: slot; anchors.right: parent.right; anchors.rightMargin: 2; anchors.verticalCenter: parent.verticalCenter; spacing: 8 }
  }
  component Limit: Column {
    id: limit
    property var it: null
    visible: !!it
    width: parent ? parent.width : 0
    enabled: page.power.is_custom === true
    opacity: enabled ? 1 : 0.5
    Item {
      width: parent.width; height: 18
      Label { x: 6; text: limit.it ? limit.it.label : ""; font.pixelSize: 13; color: Theme.secondary }
      Label { anchors.right: parent.right; anchors.rightMargin: 6; text: Math.round(slide.shown) + " W"; font.pixelSize: 13; strong: true; tabular: true }
    }
    ValueSlider {
      id: slide
      width: parent.width
      from: limit.it ? limit.it.min : 0
      to: limit.it ? limit.it.max : 1
      value: limit.it ? limit.it.current : 0
      tone: Theme.orange
      accessibleName: limit.it ? limit.it.label : ""
      onPicked: v => page.svc.set(["--set-ppt", limit.it.id, Math.round(v)])
    }
  }
  component Reading: Column {
    id: reading
    property string value: ""
    property string caption: ""
    width: 82
    Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: reading.value; font.pixelSize: 17; strong: true; tabular: true }
    Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: reading.caption; font.pixelSize: 11; color: Theme.secondary }
  }

  Column {
    id: col
    width: parent.width
    spacing: 12

    Item {
      width: parent.width
      height: 40
      Reveal { id: rvHead; trigger: page.shown; delay: 30 }
      transform: rvHead.move
      Column {
        anchors.left: parent.left
        anchors.leftMargin: 6
        anchors.right: readings.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        Label { width: parent.width; text: page.d.system && page.d.system.family ? page.d.system.family : "Legion"; font.pixelSize: 16; strong: true }
        Label {
          width: parent.width
          text: !page.svc.state ? I18n.t("Okunuyor…") : page.word(page.power.current_id)
          font.pixelSize: 12
          color: Theme.secondary
        }
      }
      Row {
        id: readings
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        Reading { width: 52; value: page.degrees(page.heat.cpu_package); caption: "CPU" }
        Reading { width: 52; value: page.degrees(page.heat.gpu_temp); caption: "GPU" }
        Reading { visible: page.has(page.fans.rpm); value: page.has(page.fans.rpm) ? page.fans.rpm : ""; caption: I18n.t("dev/dk") }
      }
    }

    // The engine's own words, whole.
    Label {
      x: 6
      width: parent.width - 12
      visible: page.svc.error !== ""
      text: page.svc.error
      wrapMode: Text.Wrap
      maximumLineCount: 3
      font.pixelSize: 12
      color: Theme.red
    }

    Segments {
      width: parent.width
      height: 36
      options: page.hw.available === true ? ["power", "battery", "light", "gpu"] : ["power", "battery", "gpu"]
      value: page.part
      labelOf: p => page.word(p)
      onPicked: p => page.part = p
    }

    // ---- power
    Column {
      width: parent.width
      spacing: 10
      visible: page.part === "power" && !!page.svc.state
      Segments {
        width: parent.width
        fontSize: 12
        options: (page.power.available_modes || []).map(m => m.id)
        value: page.power.current_id || ""
        labelOf: m => page.word(m)
        toneOf: m => m === "quiet" ? Theme.blue : m === "performance" ? Theme.red : m === "extreme" || m === "custom" ? Theme.orange : Theme.chip
        onPicked: m => page.svc.set(["--set-power", m])
      }
      Label {
        x: 6
        width: parent.width - 12
        visible: page.power.ac_connected === false
        text: I18n.t("Pildeyken yalnızca Sessiz ve Dengeli")
        font.pixelSize: 12
        color: Theme.tertiary
      }
      Limit { it: page.power.custom && page.power.custom.available ? page.power.custom.pl1 : null }
      Limit { it: page.power.custom && page.power.custom.available ? page.power.custom.pl2 : null }
      Label {
        x: 6
        width: parent.width - 12
        visible: page.power.is_custom !== true && !!page.power.custom && page.power.custom.available === true
        text: I18n.t("Sınırlar Özel modda ayarlanır")
        font.pixelSize: 12
        color: Theme.tertiary
      }
      Line {
        visible: page.fans.manual_available === true
        title: I18n.t("Fanlar")
        detail: page.fans.mode === "auto" ? I18n.t("Otomatik") : page.has(page.fans.pwm_percent) ? page.fans.pwm_percent + "%" : ""
        ValueSlider {
          width: 190
          from: 0; to: 100; step: 5
          value: page.fans.pwm_percent || 0
          accessibleName: I18n.t("Fanlar")
          onPicked: v => page.svc.set(["--set-fan-speed", Math.round(v)])
        }
        Chip { text: I18n.t("Otomatik"); on: page.fans.mode === "auto"; onClicked: page.svc.set(["--set-fan-mode", "auto"]) }
      }
    }

    // ---- battery
    Column {
      width: parent.width
      spacing: 6
      visible: page.part === "battery" && !!page.svc.state
      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 14
        Reading { value: page.has(page.battery.percent) ? Math.round(page.battery.percent) + "%" : "–"; caption: I18n.t("Dolu") }
        Reading { value: page.has(page.battery.health_percent) ? Math.round(page.battery.health_percent) + "%" : "–"; caption: I18n.t("Sağlık") }
        Reading { value: page.has(page.battery.cycle_count) ? page.battery.cycle_count : "–"; caption: I18n.t("Döngü") }
        Reading { value: page.has(page.battery.power_now_w) ? page.battery.power_now_w.toFixed(1) + " W" : "–"; caption: I18n.t("Akım") }
      }
      Item { width: 1; height: 2 }
      Segments {
        width: parent.width
        options: (page.battery.available_modes || []).filter(m => m.available).map(m => m.id)
        visible: options.length > 0
        value: page.battery.mode || ""
        labelOf: m => page.word(m)
        toneOf: m => m === "conservation" ? Theme.green : m === "rapid" ? Theme.orange : Theme.chip
        onPicked: m => page.svc.set(["--set-battery-mode", m])
      }
      Line {
        title: I18n.t("Gece şarjı")
        detail: I18n.t("Gece yavaş dolar, sabaha hazır olur")
        Switch { on: page.battery.overnight === true; accessibleName: I18n.t("Gece şarjı"); onToggled: page.svc.set(["--set-overnight", on ? 0 : 1]) }
      }
      Line {
        visible: page.has(page.battery.usb_charging)
        title: I18n.t("Kapalıyken USB şarjı")
        Switch { on: page.battery.usb_charging === true; accessibleName: I18n.t("Kapalıyken USB şarjı"); onToggled: page.svc.set(["--set-usb-charging", on ? 0 : 1]) }
      }
      Line {
        visible: page.has(page.input.fn_lock)
        title: I18n.t("Fn kilidi")
        Switch { on: page.input.fn_lock === true; accessibleName: I18n.t("Fn kilidi"); onToggled: page.svc.set(["--set-fn-lock", on ? 0 : 1]) }
      }
    }

    // ---- lights
    Column {
      width: parent.width
      spacing: 10
      visible: page.part === "light" && page.hw.available === true
      Line {
        title: page.light.model ? page.light.model.label || I18n.t("Klavye") : I18n.t("Klavye")
        detail: page.light.permissions_installed === false ? I18n.t("Bir kez parolanı ister") : ""
        IslandButton {
          visible: page.light.permissions_installed === false
          size: 32; fontSize: 13; text: I18n.t("Kur"); prominent: true; tint: Theme.blue
          onClicked: { page.svc.set(["--install-lighting-permissions"]); page.island.collapse() }
        }
        ValueSlider {
          width: 170
          from: 0
          to: page.hw.brightness_max || 9
          value: page.light.brightness || 0
          enabled: page.light.on === true
          accessibleName: I18n.t("Parlaklık")
          onPicked: v => page.svc.set(["--set-lighting-brightness", Math.round(v)])
        }
        Switch { anchors.verticalCenter: parent.verticalCenter; on: page.light.on === true; accessibleName: I18n.t("Işıklar"); onToggled: page.svc.set(["--set-lighting-power", on ? 0 : 1]) }
      }
      Flow {
        width: parent.width
        spacing: 6
        visible: page.colored && !paint.on
        Repeater {
          model: page.hw.effects || []
          delegate: Chip {
            required property string modelData
            text: page.word(modelData)
            on: page.light.effect === modelData
            onClicked: { page.painted = ({}); page.svc.set(["--set-lighting-effect", modelData]) }
          }
        }
      }
      Swatches {
        id: swatches
        visible: page.colored
        anchors.horizontalCenter: parent.horizontalCenter
        property string brush: ""
        value: brush || page.light.color || ""
        onPicked: c => { brush = c; if (!paint.on) page.svc.set(["--set-lighting-color", c]) }
      }
      Line {
        visible: page.colored && !paint.on
        title: I18n.t("Temanın rengi")
        Switch { on: page.light.sync_theme === true; accessibleName: I18n.t("Temanın rengi"); onToggled: { swatches.brush = ""; page.svc.set(["--set-theme-sync", on ? 0 : 1]) } }
      }
      Line {
        visible: page.perKey && page.light.model.logo === true && !paint.on
        title: I18n.t("Kapaktaki logo")
        Switch { on: page.light.logo_on === true; accessibleName: I18n.t("Kapaktaki logo"); onToggled: page.svc.set(["--set-lighting-logo", on ? 0 : 1]) }
      }
      Line {
        visible: page.perKey
        title: I18n.t("Tuşları tek tek boya")
        detail: paint.on ? I18n.t("Renk seç, sonra tuşlara tıkla") : ""
        Switch { id: paint; onToggled: { on = !on; page.painted = ({}) } }
      }
      Flow {
        width: parent.width
        spacing: 6
        visible: page.perKey && paint.on
        Repeater {
          model: page.hw.groups || []
          delegate: Chip {
            required property string modelData
            text: page.word(modelData)
            onClicked: page.svc.set(["--set-lighting-group", modelData, swatches.value || "#ffffff"])
          }
        }
      }
      KeyGrid {
        width: parent.width
        visible: page.perKey && paint.on
        keys: visible && page.hw.layout ? page.hw.layout.keys.map(k => ({ id: k.code, x: k.x, y: k.y, w: k.w, h: k.h, label: k.label })) : []
        paintOf: id => page.painted[id] || ""
        onPicked: id => {
          var next = Object.assign({}, page.painted)
          next[id] = swatches.value || "#ffffff"
          page.painted = next
          page.svc.set(["--set-lighting-keymap", JSON.stringify(next)])
        }
      }
    }

    // ---- graphics
    Column {
      width: parent.width
      spacing: 6
      visible: page.part === "gpu" && !!page.svc.state
      Line {
        title: page.gpu.name || "GPU"
        detail: [page.gpu.working_label, page.gpu.status, page.has(page.gpu.power_draw_w) ? page.gpu.power_draw_w.toFixed(0) + " W" : "",
          page.has(page.gpu.utilization) ? page.gpu.utilization + "%" : ""].filter(x => x).join(" · ")
      }
      Repeater {
        model: (page.gpu.processes || []).slice(0, 5)
        delegate: Label {
          required property var modelData
          x: 6
          width: col.width - 12
          text: "• " + modelData.name + (modelData.mem_mb ? " · " + modelData.mem_mb + " MiB" : "")
          font.pixelSize: 12
          color: Theme.secondary
        }
      }
      Line {
        visible: page.gpu.can_deactivate === true
        title: I18n.t("NVIDIA'yı uyut")
        detail: (page.gpu.processes || []).length ? I18n.t("Önce onu kullanan uygulamaları kapat") : I18n.t("Pil için; gerekince uyanır")
        IslandButton {
          size: 32; fontSize: 13; text: I18n.t("Uyut")
          enabled2: !(page.gpu.processes || []).length
          onClicked: page.svc.set(["--deactivate-dgpu"])
        }
      }
      Line {
        visible: page.gpu.overclock_available === true
        title: I18n.t("GPU hız aşırtma")
        Switch { on: page.gpu.overclock === true; accessibleName: I18n.t("GPU hız aşırtma"); onToggled: page.svc.set(["--set-gpu-oc", on ? 0 : 1]) }
      }
    }
  }
}
