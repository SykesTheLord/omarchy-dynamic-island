import QtQuick
import "../components"

// Mice, keyboards and headsets (services/DevicesService.qml): their battery,
// and on a click the settings each one has. A VIA or Vial keyboard shows its
// keys, layer by layer; click one and choose what it does.
Page {
  id: page

  property var island
  readonly property var svc: island.devices
  readonly property var map: svc.keymap
  property string key: ""          // the key being changed, "row,col"
  property string group: "letters"

  implicitHeight: flick.height + 12
  onShownChanged: if (!shown) { svc.show(""); key = "" }
  Connections { target: page.svc; function onOpenChanged() { page.key = "" } }

  readonly property var words: ({
    presets: I18n.t("DPI basamakları"), rate: I18n.t("Sorgu hızı"), color: I18n.t("Işık rengi"), dpi: "DPI",
    smooth: I18n.t("Yumuşak kaydırma"), invert: I18n.t("Ters kaydırma"), sidetone: I18n.t("Kendi sesin"), anc: I18n.t("Gürültü kontrolü"),
    lights: I18n.t("Işıklar"), sleep: I18n.t("Kendiliğinden kapanma"), light: I18n.t("Parlaklık"),
    letters: I18n.t("Harfler"), numbers: I18n.t("İşaretler"), keys: I18n.t("Tuşlar"), functions: "F1–F24", numpad: I18n.t("Sayılar"),
    media: I18n.t("Medya"), layers: I18n.t("Katmanlar") })
  function valueWord(key, v) {
    if (key === "anc") return v === "0" ? I18n.t("Kapalı") : v === "1" ? I18n.t("Gürültü engelleme") : I18n.t("Ortam sesi")
    if (key === "lights") return v === "0" ? I18n.t("Kapalı") : I18n.t("Açık")
    if (key === "sleep") return v === "0" ? I18n.t("Hiç") : I18n.t("%1 dk").arg(v)
    if (key === "rate") return v + " Hz"
    return v
  }
  function status(d) {
    if (d.access === false) return I18n.t("Erişim gerekiyor")
    if (d.battery >= 0) return (d.charging ? I18n.t("Şarj oluyor") + " · " : "") + (d.rough ? "~" : "") + d.battery + "%"
    if (d.error) return I18n.t("Yanıt vermiyor")
    if (d.id.indexOf("via:") === 0) return I18n.t("Tuş düzeni değiştirilebilir")
    return I18n.t("Uyuyor ya da kapalı")
  }
  function trouble(e) { return e === "grant" ? I18n.t("Erişim verilmedi") : e ? I18n.t("Olmadı: %1").arg(e) : "" }

  Flickable {
    id: flick
    width: parent.width
    height: Math.min(col.implicitHeight, 600)
    contentHeight: col.implicitHeight
    clip: contentHeight > height
    boundsBehavior: Flickable.StopAtBounds
    interactive: false
    ListWheel { list: flick }

    Column {
      id: col
      width: parent.width
      spacing: 8

      Item {
        width: parent.width
        height: 40
        Column {
          x: 6
          width: parent.width - 60
          anchors.verticalCenter: parent.verticalCenter
          spacing: 1
          Label { width: parent.width; text: I18n.t("Aygıtlar"); font.pixelSize: 16; strong: true }
          Label {
            width: parent.width
            text: page.trouble(page.svc.error) || I18n.t("%1 bağlı").arg(page.svc.devices.length)
            font.pixelSize: 12
            color: page.svc.error ? Theme.red : Theme.secondary
          }
        }
        IslandButton {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          size: 36
          icon: "restart"
          accessibleName: I18n.t("Yenile")
          onClicked: page.svc.refresh()
        }
      }

      // ---- access, once
      Rectangle {
        width: parent.width
        height: 56
        radius: 18
        visible: page.svc.closed.length > 0
        color: Theme.fill
        Column {
          x: 14
          width: parent.width - allow.width - 38
          anchors.verticalCenter: parent.verticalCenter
          spacing: 1
          Label { width: parent.width; text: I18n.t("Aygıtlarla konuşmaya izin ver"); font.pixelSize: 14; strong: true }
          Label { width: parent.width; text: I18n.t("Yalnızca ayar kanalı, yazdıkların değil"); font.pixelSize: 12; color: Theme.secondary }
        }
        IslandButton {
          id: allow
          anchors.right: parent.right
          anchors.rightMargin: 12
          anchors.verticalCenter: parent.verticalCenter
          size: 34; fontSize: 13
          text: I18n.t("İzin ver")
          prominent: true
          tint: Theme.blue
          enabled2: !page.svc.granting
          onClicked: { page.svc.grant(); page.island.collapse() }
        }
      }

      Repeater {
        model: page.svc.devices
        delegate: Rectangle {
          id: row
          required property var modelData
          readonly property bool expanded: page.svc.open === modelData.id
          readonly property string missing: !modelData.more && modelData.tool && page.svc.tools[modelData.tool] === false ? modelData.tool : ""
          width: col.width
          height: 54 + (expanded ? body.implicitHeight + 14 : 0)
          radius: 18
          color: area.containsMouse && modelData.more ? Theme.fillHover : Theme.fill
          activeFocusOnTab: modelData.more
          border.width: activeFocus ? 2 : 0
          border.color: Theme.focusRing
          function flip() { if (modelData.more) page.svc.show(expanded ? "" : modelData.id) }
          Keys.onPressed: event => {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) { flip(); event.accepted = true }
          }
          Accessible.role: Accessible.Button
          Accessible.name: modelData.name + ", " + page.status(modelData)
          Accessible.onPressAction: flip()

          MouseArea { id: area; width: parent.width; height: 54; hoverEnabled: true; cursorShape: row.modelData.more ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: row.flip() }
          Icon { id: mark; x: 15; y: 17; size: 20; name: row.modelData.kind === "headset" ? "headphones" : row.modelData.kind; color: Theme.secondary }
          Column {
            anchors.left: mark.right
            anchors.leftMargin: 13
            anchors.right: side.left
            anchors.rightMargin: 10
            y: Math.round((54 - height) / 2)
            spacing: 1
            Label { width: parent.width; text: row.modelData.name; font.pixelSize: 14; strong: true }
            Label {
              width: parent.width
              text: page.status(row.modelData) + (row.missing ? " · " + I18n.t("Ayarlar için %1 kur").arg(row.missing) : "")
              font.pixelSize: 12
              color: Theme.secondary
            }
          }
          Row {
            id: side
            anchors.right: parent.right
            anchors.rightMargin: 14
            height: 54
            spacing: 10
            ProgressRing {
              visible: row.modelData.battery >= 0
              anchors.verticalCenter: parent.verticalCenter
              width: 24; height: 24
              thickness: 3
              progress: Math.max(0, row.modelData.battery) / 100
              color: row.modelData.battery <= 15 && !row.modelData.charging ? Theme.red : row.modelData.battery <= 30 && !row.modelData.charging ? Theme.orange : Theme.green
            }
            Icon {
              anchors.verticalCenter: parent.verticalCenter
              visible: row.modelData.more
              name: "chevron-down"
              size: 16
              color: Theme.tertiary
              rotation: row.expanded ? 180 : 0
              Behavior on rotation { NumberAnimation { duration: Theme.ms(200) } }
            }
          }

          // ---- its settings
          Column {
            id: body
            x: 14
            y: 54
            width: parent.width - 28
            spacing: 10
            visible: row.expanded

            Label {
              visible: page.svc.loading && !page.svc.controls.length && !page.map
              text: I18n.t("Okunuyor…")
              font.pixelSize: 13
              color: Theme.tertiary
            }

            Repeater {
              model: row.expanded ? page.svc.controls : []
              delegate: Column {
                id: ctl
                required property var modelData
                readonly property string word: page.words[modelData.label || modelData.key] || modelData.key
                // Too many choices for buttons (every DPI step): a slider over them.
                readonly property bool many: modelData.type === "choice" && modelData.options.length > 5
                width: body.width
                spacing: 6
                Item {
                  width: parent.width
                  height: 24
                  Label { anchors.verticalCenter: parent.verticalCenter; text: ctl.word; font.pixelSize: 13; color: Theme.secondary }
                  Label {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: ctl.many
                    text: ctl.many ? ctl.modelData.options[Math.round(steps.shown)] || "" : ""
                    font.pixelSize: 13
                    strong: true
                  }
                  Switch {
                    anchors.right: parent.right
                    visible: ctl.modelData.type === "toggle"
                    on: ctl.modelData.value === true
                    accessibleName: ctl.word
                    onToggled: page.svc.set(ctl.modelData.key, on ? "false" : "true")
                  }
                }
                Segments {
                  width: parent.width
                  height: 34
                  visible: ctl.modelData.type === "choice" && !ctl.many
                  options: visible ? ctl.modelData.options : []
                  value: String(ctl.modelData.value)
                  labelOf: v => page.valueWord(ctl.modelData.label || ctl.modelData.key, v)
                  onPicked: v => page.svc.set(ctl.modelData.key, v)
                }
                ValueSlider {
                  id: steps
                  width: parent.width
                  visible: ctl.many || ctl.modelData.type === "range"
                  from: ctl.many ? 0 : ctl.modelData.min || 0
                  to: ctl.many ? ctl.modelData.options.length - 1 : ctl.modelData.max || 1
                  value: ctl.many ? ctl.modelData.options.indexOf(String(ctl.modelData.value)) : Number(ctl.modelData.value) || 0
                  accessibleName: ctl.word
                  onPicked: v => page.svc.set(ctl.modelData.key, ctl.many ? ctl.modelData.options[Math.round(v)] : Math.round(v))
                }
                // The steps the mouse's own button goes through.
                Row {
                  spacing: 6
                  visible: ctl.modelData.type === "presets"
                  Repeater {
                    model: ctl.modelData.type === "presets" ? ctl.modelData.options : []
                    delegate: Chip {
                      required property string modelData
                      readonly property var chosen: String(ctl.modelData.value).split(",").filter(x => x)
                      text: modelData
                      on: chosen.indexOf(modelData) !== -1
                      onClicked: {
                        var next = on ? chosen.filter(x => x !== modelData) : chosen.concat([modelData])
                        if (next.length > 0 && next.length <= ctl.modelData.max)
                          page.svc.set(ctl.modelData.key, next.sort((a, b) => a - b).join(","))
                      }
                    }
                  }
                }
                Row {
                  spacing: 10
                  visible: ctl.modelData.type === "color"
                  Swatches { anchors.verticalCenter: parent.verticalCenter; spacing: 5; value: String(ctl.modelData.value); onPicked: c => page.svc.set(ctl.modelData.key, c) }
                  Chip { anchors.verticalCenter: parent.verticalCenter; visible: ctl.modelData.rainbow === true; text: I18n.t("Gökkuşağı"); on: ctl.modelData.value === "rainbow"; onClicked: page.svc.set(ctl.modelData.key, "rainbow") }
                }
              }
            }

            // ---- keymap
            Item {
              width: parent.width
              height: 40
              visible: !!page.map && page.map.missing
              Column {
                width: parent.width - fetch.width - 12
                anchors.verticalCenter: parent.verticalCenter
                Label { width: parent.width; text: I18n.t("Klavyenin çizimi yok"); font.pixelSize: 13 }
                Label { width: parent.width; text: I18n.t("Yalnızca model numarası usevia.app'e gider"); font.pixelSize: 12; color: Theme.secondary }
              }
              IslandButton { id: fetch; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; size: 32; fontSize: 13; text: I18n.t("İndir"); enabled2: !page.svc.loading; onClicked: page.svc.fetchLayout() }
            }
            Row {
              spacing: 6
              visible: !!page.map && !page.map.missing
              Repeater {
                model: page.map && !page.map.missing ? Math.min(10, page.map.layers) : 0
                delegate: Chip {
                  required property int index
                  text: String(index)
                  accessibleName: I18n.t("Katman %1").arg(index)
                  on: !!page.map && page.map.layer === index
                  onClicked: { page.key = ""; page.svc.loadLayer(index) }
                }
              }
              IslandButton {
                visible: !!page.svc.undo && !!page.map && page.svc.undo.layer === page.map.layer
                size: 30; fontSize: 12
                text: I18n.t("Geri al")
                onClicked: page.svc.remap(page.svc.undo.id, page.svc.undo.code, true)
              }
            }
            KeyGrid {
              width: parent.width
              visible: !!page.map && page.map.keys.length > 0
              keys: page.map ? page.map.keys : []
              current: page.key
              onPicked: id => page.key = page.key === id ? "" : id
            }
            Label {
              visible: !!page.map && page.map.keys.length > 0 && page.key === ""
              text: I18n.t("Değiştirmek için bir tuşa tıkla")
              font.pixelSize: 12
              color: Theme.tertiary
            }
            Flow {
              width: parent.width
              spacing: 6
              visible: page.key !== ""
              Repeater {
                model: page.map && page.map.palette ? page.map.palette.map(g => g.group) : []
                delegate: Chip { required property string modelData; text: page.words[modelData] || modelData; on: page.group === modelData; onClicked: page.group = modelData }
              }
            }
            Flow {
              width: parent.width
              spacing: 5
              visible: page.key !== ""
              Repeater {
                model: { var g = page.map && page.map.palette ? page.map.palette.find(x => x.group === page.group) : null; return g ? g.keys : [] }
                delegate: IslandButton {
                  required property var modelData
                  size: 30; fontSize: 12
                  text: modelData[0] === 0 ? I18n.t("Boş") : modelData[0] === 1 ? I18n.t("Alttaki katman") : modelData[1]
                  onClicked: { page.svc.remap(page.key, modelData[0], false); page.key = "" }
                }
              }
            }
          }
        }
      }
    }
  }
}
