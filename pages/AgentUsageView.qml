import QtQuick
import "../components"

// The AI page's usage view: every agent and provider with something to show
// (services/AgentUsageService.qml), one at a time: limits, balance or spend,
// the last week by day, models, accounts.
Column {
  id: view

  property var island
  property bool shown: false
  property string picked: ""         // a record id; see open()
  signal closed()

  readonly property var usage: island.agentUsage
  readonly property var agent: usage.find(picked) || usage.providers[0] || null
  property bool adding: false

  spacing: 12
  onShownChanged: if (!shown) adding = false

  // Antigravity's record is Gemini's; the rest go by the same name.
  function open(agentId) { picked = agentId === "antigravity" ? "agy" : agentId === "cursor-agent" ? "cursor" : agentId }

  function tokens(n) {
    var u = ["", "K", "M", "B", "T"], i = 0
    while (n >= 1000 && i < 4) { n /= 1000; i++ }
    return (i && n < 10 ? n.toFixed(1) : Math.round(n)) + u[i]
  }
  function money(n, currency) {
    return (currency === "USD" ? "$" : currency === "EUR" ? "€" : currency === "CNY" ? "¥" : currency + " ") + n.toFixed(2)
  }
  function tone(used) { return used >= 0.9 ? Theme.red : used >= 0.7 ? Theme.orange : Theme.blue }
  function limitName(label) {
    return /session|5-hour/i.test(label) ? I18n.t("5 saatlik") : /^weekly( \(7-day\))?$/i.test(label) ? I18n.t("Haftalık")
      : /^monthly/i.test(label) ? I18n.t("Aylık") : label
  }
  function until(iso) {
    var m = Math.round((Date.parse(iso) - island.nowMs) / 60000)
    if (!(m > 0)) return ""
    return m < 60 ? I18n.t("%1 dk").arg(m) : m < 2880 ? I18n.t("%1 sa %2 dk").arg(Math.floor(m / 60)).arg(m % 60)
      : I18n.t("%1 gün").arg(Math.round(m / 1440))
  }
  function modelName(raw) {
    var name = raw.replace(/^.*\//, "").replace(/-\d{8}$/, "")
    var m = /^claude-([a-z]+)-(\d+)(?:-(\d+))?$/.exec(name)
    return m ? m[1].charAt(0).toUpperCase() + m[1].slice(1) + " " + m[2] + (m[3] ? "." + m[3] : "") : name
  }
  function dayName(date) {
    var p = date.split("-").map(Number)
    return p.length === 3 ? Qt.locale(island.localeName).toString(new Date(p[0], p[1] - 1, p[2]), "ddd") : ""
  }

  component Meter: Rectangle {
    id: meter
    property real value: 0
    property color tone: Theme.blue
    height: 5
    radius: 2.5
    color: Theme.fillHover
    Rectangle {
      width: Math.max(meter.value > 0 ? 5 : 0, meter.width * Math.min(1, meter.value))
      height: parent.height
      radius: 2.5
      color: meter.tone
      Behavior on width { NumberAnimation { duration: Theme.ms(400); easing.type: Easing.OutCubic } }
    }
  }
  // A name, a meter and a figure on one line.
  component Gauge: Item {
    id: gauge
    property string name: ""
    property string figure: ""
    property string note: ""
    property bool strongNote: false
    property real value: 0
    property color tone: Theme.blue
    width: parent ? parent.width : 0
    height: 22
    Label { id: gaugeName; x: 6; width: 128; anchors.verticalCenter: parent.verticalCenter; text: gauge.name; font.pixelSize: 12; color: Theme.secondary }
    Meter {
      anchors.left: gaugeName.right
      anchors.leftMargin: 8
      anchors.right: gaugeFigure.left
      anchors.rightMargin: 10
      anchors.verticalCenter: parent.verticalCenter
      value: gauge.value
      tone: gauge.tone
    }
    Label {
      id: gaugeFigure
      anchors.right: gaugeNote.left
      width: 46
      anchors.verticalCenter: parent.verticalCenter
      horizontalAlignment: Text.AlignRight
      text: gauge.figure
      font.pixelSize: 12
      strong: true
      tabular: true
    }
    Label {
      id: gaugeNote
      anchors.right: parent.right
      anchors.rightMargin: 6
      width: 84
      anchors.verticalCenter: parent.verticalCenter
      horizontalAlignment: Text.AlignRight
      text: gauge.note
      font.pixelSize: gauge.strongNote ? 12 : 11
      strong: gauge.strongNote
      tabular: true
      color: gauge.strongNote ? Theme.fg : Theme.tertiary
    }
    Accessible.role: Accessible.StaticText
    Accessible.name: name + " " + figure + " " + note
  }
  component Title: Label { x: 6; width: parent ? parent.width - 12 : 0; font.pixelSize: 12; strong: true; color: Theme.tertiary }

  // ---- header
  Item {
    width: parent.width
    height: 38
    IslandButton {
      id: back
      anchors.verticalCenter: parent.verticalCenter
      size: 34
      icon: "chevron-up"
      rotation: -90
      accessibleName: I18n.t("Geri")
      onClicked: view.adding ? view.adding = false : view.closed()
    }
    Column {
      anchors.left: back.right
      anchors.leftMargin: 12
      anchors.right: tools.left
      anchors.rightMargin: 10
      anchors.verticalCenter: parent.verticalCenter
      Label { width: parent.width; text: view.adding ? I18n.t("Abonelik ekle") : I18n.t("Kullanım"); font.pixelSize: 15; strong: true }
      Label {
        width: parent.width
        font.pixelSize: 12
        color: view.usage.note ? Theme.red : Theme.secondary
        text: view.usage.note === "default" ? I18n.t("Varsayılan yapılamadı: kurulu değil")
          : view.usage.note ? I18n.t("Hesap değiştirilemedi")
          : view.adding ? I18n.t("Giriş bir terminalde açılır")
          : view.usage.busy ? I18n.t("Yenileniyor…")
          : I18n.t("Bu hafta %1 token").arg(view.tokens(view.usage.weekTokens))
      }
    }
    Row {
      id: tools
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: 8
      visible: !view.adding
      IslandButton { size: 34; icon: "restart"; enabled2: !view.usage.busy; accessibleName: I18n.t("Yenile"); onClicked: view.usage.refresh() }
      IslandButton { size: 34; icon: "plus"; accessibleName: I18n.t("Abonelik ekle"); onClicked: view.adding = true }
    }
  }

  // ---- adding a subscription
  Flow {
    visible: view.adding
    width: parent.width
    spacing: 8
    Repeater {
      model: view.usage.signIns
      delegate: IslandButton {
        required property var modelData
        size: 34
        fontSize: 13
        text: modelData.name
        // The sign-in's window must not sit under the open island.
        onClicked: { view.usage.signIn(modelData.id); view.island.collapse() }
      }
    }
  }

  // ---- which agent
  ListView {
    id: chips
    visible: !view.adding && view.usage.providers.length > 1
    width: parent.width
    height: 32
    orientation: ListView.Horizontal
    boundsBehavior: Flickable.StopAtBounds
    spacing: 6
    clip: true
    model: view.usage.providers
    currentIndex: view.agent ? view.usage.providers.indexOf(view.agent) : -1
    highlightMoveDuration: Theme.ms(200)
    onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
    onCountChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
    WheelHandler {
      enabled: chips.contentWidth > chips.width
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      onWheel: event => {
        var d = event.angleDelta.y || event.angleDelta.x
        chips.contentX = Math.max(0, Math.min(chips.contentWidth - chips.width, chips.contentX - d / 120 * 60))
      }
    }
    delegate: IslandButton {
      required property var modelData
      readonly property bool current: !!view.agent && view.agent.id === modelData.id
      size: 32
      fontSize: 13
      text: modelData.name
      tint: current ? Theme.fg : Theme.secondary
      fillColor: current ? Theme.fillPressed : Theme.fill
      onClicked: view.picked = modelData.id
    }
  }

  Label {
    visible: !view.adding && !view.agent
    width: parent.width
    topPadding: 14
    bottomPadding: 14
    horizontalAlignment: Text.AlignHCenter
    text: view.usage.loaded && !view.usage.busy ? I18n.t("Henüz kullanım yok") : I18n.t("Yenileniyor…")
    font.pixelSize: 13
    color: Theme.secondary
  }

  // ---- the agent
  Flickable {
    id: scroll
    visible: !view.adding && !!view.agent
    width: parent.width
    height: Math.min(body.implicitHeight, 440)
    contentHeight: body.implicitHeight
    clip: contentHeight > height
    boundsBehavior: Flickable.StopAtBounds
    ListWheel { list: scroll }

    Column {
      id: body
      readonly property var a: view.agent
      width: scroll.width
      spacing: 12
      onAChanged: scroll.contentY = 0

      Item {
        width: parent.width
        height: 34
        Column {
          anchors.left: parent.left
          anchors.leftMargin: 6
          anchors.right: choices.left
          anchors.rightMargin: 10
          anchors.verticalCenter: parent.verticalCenter
          Label { width: parent.width; text: body.a ? body.a.name + (body.a.plan ? "  ·  " + body.a.plan : "") : ""; font.pixelSize: 14; strong: true }
          Label {
            width: parent.width
            visible: text !== ""
            text: !body.a ? "" : body.a.status ? body.a.status : body.a.stale && body.a.limits.length ? I18n.t("Son bilinen sınırlar") : ""
            font.pixelSize: 11
            color: Theme.orange
          }
        }
        Row {
          id: choices
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: 8
          IslandButton {
            visible: !!body.a && body.a.help !== "" && view.usage.canSignIn(body.a.id)
            size: 32
            fontSize: 12
            text: I18n.t("Giriş yap")
            prominent: true
            tint: Theme.blue
            onClicked: { view.usage.signIn(body.a.id); view.island.collapse() }
          }
          IslandButton {
            readonly property bool isDefault: !!body.a && !!view.usage.harness[body.a.id] && view.usage.harness[body.a.id] === view.usage.defaultAgent
            visible: !!body.a && !!view.usage.harness[body.a.id]
            size: 32
            fontSize: 12
            icon: isDefault ? "check" : ""
            iconSize: 13
            text: isDefault ? I18n.t("Varsayılan") : I18n.t("Varsayılan yap")
            tint: isDefault ? Theme.secondary : Theme.fg
            onClicked: if (!isDefault) view.usage.makeDefault(body.a.id)
          }
        }
      }

      // ---- limits, or money
      Column {
        width: parent.width
        spacing: 2
        visible: !!body.a && (body.a.limits.length > 0 || !!body.a.balance || !!body.a.spend)
        Repeater {
          model: body.a && body.a.accounts.length < 2 ? body.a.limits : []
          delegate: Gauge {
            required property var modelData
            name: view.limitName(modelData.label)
            value: modelData.used
            figure: Math.round(modelData.used * 100) + "%"
            note: view.until(modelData.resetsAt)
            tone: view.tone(modelData.used)
          }
        }
        Gauge {
          readonly property var b: body.a ? body.a.balance : null
          visible: !!b
          strongNote: true
          name: I18n.t("Kalan bakiye")
          value: b && b.funded > 0 ? 1 - b.left / b.funded : 0
          tone: view.tone(value)
          note: b ? view.money(b.left, b.currency) : ""
        }
        Gauge {
          readonly property var s: body.a && !body.a.balance ? body.a.spend : null
          visible: !!s
          strongNote: true
          name: s && s.cap > 0 ? I18n.t("Bu ay harcanan") : I18n.t("Son 30 gün")
          value: s && s.cap > 0 ? s.amount / s.cap : 0
          tone: view.tone(value)
          note: s ? (s.estimated ? "≈ " : "") + view.money(s.amount, s.currency) : ""
        }
      }

      // ---- several accounts: one line each, and which is in use
      Column {
        width: parent.width
        spacing: 4
        visible: !!body.a && body.a.accounts.length > 1
        Title { text: I18n.t("Hesaplar") }
        Repeater {
          model: body.a && body.a.accounts.length > 1 ? body.a.accounts : []
          delegate: Rectangle {
            id: account
            required property var modelData
            width: body.width
            height: 46
            radius: 14
            color: Theme.fill
            Column {
              anchors.left: parent.left
              anchors.leftMargin: 12
              anchors.right: use.left
              anchors.rightMargin: 10
              anchors.verticalCenter: parent.verticalCenter
              Label { width: parent.width; text: account.modelData.label + (account.modelData.plan ? "  ·  " + account.modelData.plan : ""); font.pixelSize: 13; strong: true }
              Label {
                width: parent.width
                text: account.modelData.limits.map(l => view.limitName(l.label) + " " + Math.round(l.used * 100) + "%").join("  ·  ")
                font.pixelSize: 11
                tabular: true
                color: Theme.secondary
              }
            }
            IslandButton {
              id: use
              anchors.right: parent.right
              anchors.rightMargin: 8
              anchors.verticalCenter: parent.verticalCenter
              size: 30
              fontSize: 12
              enabled2: !account.modelData.active
              text: account.modelData.active ? I18n.t("Kullanımda") : I18n.t("Kullan")
              onClicked: view.usage.useAccount(body.a.id, account.modelData.id)
            }
          }
        }
      }

      // ---- today and in all
      Row {
        id: tiles
        width: parent.width
        spacing: 8
        visible: !!body.a && (body.a.sessions > 0 || body.a.prompts > 0 || body.a.modelTokens > 0)
        Repeater {
          model: !body.a ? [] : [
            { title: I18n.t("Bugün"), figure: view.tokens(body.a.todayTokens), note: I18n.count(body.a.todayPrompts, "prompt") },
            { title: I18n.t("Bu hafta"), figure: view.tokens(body.a.week), note: I18n.t("token") },
            { title: I18n.t("Toplam"), figure: view.tokens(body.a.modelTokens), note: I18n.count(body.a.sessions, "session") }]
          delegate: Rectangle {
            id: tile
            required property var modelData
            width: (tiles.width - 16) / 3
            height: 58
            radius: 16
            color: Theme.fill
            Column {
              x: 12
              width: parent.width - 20
              anchors.verticalCenter: parent.verticalCenter
              Label { width: parent.width; text: tile.modelData.title; font.pixelSize: 11; color: Theme.tertiary }
              Label { width: parent.width; text: tile.modelData.figure; font.pixelSize: 16; strong: true; tabular: true }
              Label { width: parent.width; text: tile.modelData.note; font.pixelSize: 10; color: Theme.secondary }
            }
          }
        }
      }

      // ---- the last seven days
      Column {
        width: parent.width
        spacing: 6
        visible: !!body.a && body.a.week > 0
        Title {
          text: days.hovered >= 0 && body.a && body.a.days[days.hovered]
            ? view.dayName(body.a.days[days.hovered].date) + "  ·  " + view.tokens(body.a.days[days.hovered].tokens) + " " + I18n.t("token") : I18n.t("Son 7 gün")
        }
        Row {
          id: days
          property int hovered: -1
          readonly property real peak: body.a ? body.a.days.reduce((m, d) => Math.max(m, d.tokens), 1) : 1
          x: 6
          width: parent.width - 12
          height: 72
          Repeater {
            model: body.a ? body.a.days : []
            delegate: Item {
              id: day
              required property var modelData
              required property int index
              width: days.width / Math.max(1, body.a ? body.a.days.length : 1)
              height: days.height
              Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: dayLabel.top
                anchors.bottomMargin: 4
                width: Math.min(28, parent.width - 10)
                height: Math.max(3, 50 * day.modelData.tokens / days.peak)
                radius: Math.min(5, height / 2)
                color: day.modelData.tokens > 0 ? Theme.blue : Theme.fillHover
                opacity: days.hovered < 0 || days.hovered === day.index ? 1 : 0.45
                Behavior on height { NumberAnimation { duration: Theme.ms(400); easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: Theme.ms(120) } }
              }
              Label {
                id: dayLabel
                anchors.bottom: parent.bottom
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: view.dayName(day.modelData.date)
                font.pixelSize: 10
                color: day.index === (body.a ? body.a.days.length : 0) - 1 ? Theme.fg : Theme.tertiary
              }
              HoverHandler { onHoveredChanged: if (hovered) days.hovered = day.index; else if (days.hovered === day.index) days.hovered = -1 }
              Accessible.role: Accessible.StaticText
              Accessible.name: dayLabel.text + " " + view.tokens(modelData.tokens) + " " + I18n.t("token")
            }
          }
        }
      }

      // ---- models
      Column {
        width: parent.width
        spacing: 2
        visible: !!body.a && body.a.models.length > 0
        Title { text: I18n.t("Modeller"); bottomPadding: 2 }
        Repeater {
          model: body.a ? body.a.models.slice(0, 8) : []
          delegate: Gauge {
            required property var modelData
            readonly property real share: body.a ? modelData.tokens / body.a.modelTokens : 0
            name: view.modelName(modelData.name)
            value: share
            figure: share > 0 && share < 0.01 ? "<1%" : Math.round(share * 100) + "%"
            note: view.tokens(modelData.tokens)
          }
        }
      }
    }
  }
}
