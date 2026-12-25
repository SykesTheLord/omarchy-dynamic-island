import QtQuick
import "../components"

// The machine: WireGuard tunnels (services/VpnService.qml), what closing the
// lid does (services/LidService.qml) and the shares on the local network
// (services/SharesService.qml). Each part is there only where it applies.
Page {
  id: page

  property var island
  readonly property var lid: island.lid
  readonly property var shares: island.shares
  readonly property var vpn: island.vpn

  implicitHeight: col.implicitHeight + 12

  // "DK" → its flag, drawn from two regional letters.
  function flag(country) {
    return country.length === 2 ? String.fromCodePoint(0x1F1E6 + country.charCodeAt(0) - 65, 0x1F1E6 + country.charCodeAt(1) - 65) + "  " : ""
  }
  function placeText() {
    var w = vpn.where
    if (!w) return vpn.whereFailed && !vpn.locating ? I18n.t("Konum alınamadı") : I18n.t("Konum aranıyor…")
    return flag(w.country) + ([w.city, w.country].filter(x => x).join(", ") || w.ip)
  }
  // What the tunnels do for the traffic to the internet.
  function routeText() {
    if (!vpn.active.length) return I18n.t("Doğrudan bağlantı, tünel yok")
    var t = vpn.active.find(x => x.route)
    return !t ? I18n.t("İnternet trafiği tünelden geçmiyor") : I18n.t("Tüm trafik: %1").arg(t.name) + (t.endpoint ? "  ·  " + t.endpoint : "")
  }

  function lidLabel(m) {
    return m === "suspend" ? I18n.t("Uyku") : m === "lock" ? I18n.t("Kilitle")
      : m === "ignore" ? I18n.t("Hiçbir şey") : I18n.t("Ekranı kapat")
  }
  function lidDetail(m) {
    return m === "suspend" ? I18n.t("Bilgisayar uyur")
      : m === "lock" ? I18n.t("Kilitlenir, çalışmaya devam eder")
      : m === "ignore" ? I18n.t("Hiçbir şey değişmez")
      : I18n.t("Yalnızca dahili ekran kapanır")
  }
  function ago(seconds) {
    if (!seconds) return I18n.t("Henüz taranmadı")
    var d = Math.max(0, Math.floor(island.nowMs / 1000 - seconds))
    return d < 60 ? I18n.t("Az önce tarandı") : d < 3600 ? I18n.t("%1 dk önce tarandı").arg(Math.floor(d / 60))
      : d < 86400 ? I18n.t("%1 sa önce tarandı").arg(Math.floor(d / 3600)) : I18n.t("%1 gün önce tarandı").arg(Math.floor(d / 86400))
  }

  function size(b) {
    var u = ["B", "KB", "MB", "GB", "TB"], i = 0
    while (b >= 1000 && i < 4) { b /= 1000; i++ }
    return (i && b < 10 ? b.toFixed(1) : Math.round(b)) + " " + u[i]
  }
  function tunnelText(t) {
    if (vpn.busy === t.id) return vpn.wanted ? I18n.t("Bağlanıyor…") : I18n.t("Kesiliyor…")
    var e = vpn.failed === t.id ? vpn.error : ""
    if (e === "hooks" || t.blocked === "hooks") return I18n.t("Root olarak komut çalıştırıyor: açılmaz")
    if (t.blocked === "name") return I18n.t("Dosya adı en çok 15 harf olmalı")
    if (t.blocked) return I18n.t("Okunamıyor")
    if (e) return e
    if (!t.active) return t.kind === "networkmanager" ? "NetworkManager" : t.full ? I18n.t("Tüm trafik") : I18n.t("Yalnızca kendi ağı")
    return "↓ " + size(t.down) + "/s  ↑ " + size(t.up) + "/s  ·  " + size(t.rx + t.tx)
      + (t.kind === "other" ? "  ·  " + I18n.t("Başka bir uygulamanın") : "")
  }

  component Head: Item {
    id: head
    property string icon: ""
    property string title: ""
    property string detail: ""
    property color detailColor: Theme.secondary
    default property alias actions: slot.data
    width: parent ? parent.width : 0
    height: 40
    Icon {
      id: mark
      x: 6
      anchors.verticalCenter: parent.verticalCenter
      name: head.icon
      size: 20
      color: Theme.secondary
    }
    Column {
      anchors.left: mark.right
      anchors.leftMargin: 12
      anchors.right: slot.left
      anchors.rightMargin: 10
      anchors.verticalCenter: parent.verticalCenter
      spacing: 1
      Label { width: parent.width; text: head.title; font.pixelSize: 15; strong: true }
      Label { width: parent.width; text: head.detail; font.pixelSize: 12; color: head.detailColor }
    }
    Row {
      id: slot
      anchors.right: parent.right
      anchors.rightMargin: 2
      anchors.verticalCenter: parent.verticalCenter
      spacing: 10
    }
  }

  Column {
    id: col
    width: parent.width
    spacing: 14

    // ---- WireGuard
    Column {
      width: parent.width
      spacing: 8
      visible: page.vpn.available
      Reveal { id: rvVpn; trigger: page.shown; delay: 30 }
      transform: rvVpn.move
      Head {
        icon: "shield"
        title: "VPN"
        detail: page.vpn.active.length ? I18n.t("Bağlı: %1").arg(page.vpn.active.map(t => t.name).join(", ")) : I18n.t("Bağlı değil")
        detailColor: page.vpn.active.length ? Theme.green : Theme.secondary
        IslandButton {
          size: 34
          icon: "folder"
          accessibleName: I18n.t("Profil klasörünü aç")
          visible: page.vpn.folder !== ""
          onClicked: { page.vpn.openFolder(); page.island.collapse() }
        }
      }
      // Where the internet sees this computer; a click copies the address.
      Rectangle {
        id: place
        visible: page.vpn.lookup
        width: parent.width
        height: 70
        radius: 16
        color: placeMouse.pressed ? Theme.fillPressed : placeMouse.containsMouse ? Theme.fillHover : Theme.fill
        Behavior on color { ColorAnimation { duration: Theme.ms(140) } }
        Timer { id: copied; interval: 1400 }
        MouseArea {
          id: placeMouse
          anchors.fill: parent
          hoverEnabled: true
          enabled: !!page.vpn.where || page.vpn.whereFailed
          cursorShape: Qt.PointingHandCursor
          onClicked: if (page.vpn.where) { page.vpn.copyAddress(); copied.restart() } else page.vpn.locate()
        }
        Column {
          anchors.left: parent.left
          anchors.leftMargin: 14
          anchors.right: delay.left
          anchors.rightMargin: 10
          anchors.verticalCenter: parent.verticalCenter
          spacing: 1
          Label { width: parent.width; text: page.placeText(); font.pixelSize: 14; strong: true }
          Label {
            width: parent.width
            text: copied.running ? I18n.t("Kopyalandı") : page.vpn.where ? page.vpn.where.ip + (page.vpn.where.org ? "  ·  " + page.vpn.where.org : "") : "–"
            font.pixelSize: 12
            tabular: true
            color: copied.running ? Theme.green : Theme.secondary
          }
          Label {
            width: parent.width
            text: page.routeText()
            font.pixelSize: 11
            color: page.vpn.active.length && !page.vpn.active.some(t => t.route) ? Theme.orange : Theme.tertiary
          }
        }
        Column {
          id: delay
          readonly property var p: page.vpn.ping
          visible: page.vpn.active.length > 0
          width: visible ? 76 : 0
          anchors.right: parent.right
          anchors.rightMargin: 14
          anchors.verticalCenter: parent.verticalCenter
          spacing: 1
          Label { width: parent.width; horizontalAlignment: Text.AlignRight; text: delay.p && delay.p.ms >= 0 ? delay.p.ms + " ms" : "–"; font.pixelSize: 14; strong: true; tabular: true }
          Label {
            width: parent.width
            horizontalAlignment: Text.AlignRight
            text: delay.p ? I18n.t("%1% kayıp").arg(delay.p.loss) : I18n.t("Gecikme")
            font.pixelSize: 11
            tabular: true
            color: delay.p && delay.p.loss > 0 ? Theme.orange : Theme.tertiary
          }
        }
        Accessible.role: Accessible.Button
        Accessible.name: page.placeText() + (page.vpn.where ? " " + page.vpn.where.ip : "")
      }
      ListView {
        id: tunnels
        width: parent.width
        height: Math.min(contentHeight, 178)
        clip: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        spacing: 4
        model: page.vpn.tunnels
        ListWheel { list: tunnels }
        delegate: Rectangle {
          id: tunnel
          required property var modelData
          width: tunnels.width
          height: 52
          radius: 16
          color: Theme.fill
          Column {
            x: 14
            width: parent.width - 80
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1
            Label { width: parent.width; text: tunnel.modelData.name; font.pixelSize: 14; strong: true }
            Label {
              width: parent.width
              text: page.tunnelText(tunnel.modelData)
              font.pixelSize: 12
              tabular: true
              color: page.vpn.failed === tunnel.modelData.id ? Theme.red : tunnel.modelData.blocked ? Theme.orange : Theme.secondary
            }
          }
          Switch {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            on: page.vpn.busy === tunnel.modelData.id ? page.vpn.wanted : tunnel.modelData.active
            busy: page.vpn.busy !== ""
            enabled2: tunnel.modelData.kind !== "other" && (tunnel.modelData.active || !tunnel.modelData.blocked)
            accessibleName: "VPN " + tunnel.modelData.name
            onToggled: page.vpn.setActive(tunnel.modelData.id, !tunnel.modelData.active)
          }
        }
      }
    }

    Rectangle {
      visible: page.vpn.available && (page.lid.available || page.shares.available)
      width: parent.width
      height: 1
      color: Theme.hairline
    }

    // ---- the lid
    Column {
      width: parent.width
      spacing: 10
      visible: page.lid.available
      Reveal { id: rvLid; trigger: page.shown; delay: 40 }
      transform: rvLid.move

      Head {
        icon: "laptop"
        title: I18n.t("Kapak kapanınca")
        detail: page.lid.error === "set" ? I18n.t("Değiştirilemedi")
          : page.lid.error === "install" ? I18n.t("Kurulmadı")
          : !page.lid.helperInstalled ? I18n.t("Bir kez parolanı ister")
          : page.lidDetail(page.lid.shownMode)
        detailColor: page.lid.error ? Theme.red : Theme.secondary
        IslandButton {
          visible: !page.lid.helperInstalled
          size: 34
          text: I18n.t("Kur")
          fontSize: 13
          prominent: true
          tint: Theme.blue
          enabled2: !page.lid.installing
          accessibleName: I18n.t("Kapak ayarını kur")
          // The password dialog must not sit under the open island.
          onClicked: { page.lid.install(); page.island.collapse() }
        }
      }
      Segments {
        width: parent.width
        enabled: page.lid.helperInstalled
        opacity: enabled ? 1 : 0.4
        options: page.lid.modes
        value: page.lid.shownMode
        labelOf: m => page.lidLabel(m)
        onPicked: m => page.lid.setMode(m)
      }
    }

    Rectangle {
      visible: page.lid.available && page.shares.available
      width: parent.width
      height: 1
      color: Theme.hairline
    }

    // ---- network shares
    Column {
      width: parent.width
      spacing: 8
      visible: page.shares.available
      Reveal { id: rvShares; trigger: page.shown; delay: 110 }
      transform: rvShares.move

      Head {
        icon: "server"
        title: I18n.t("Ağ paylaşımları")
        detail: page.shares.busy === "scan" || page.shares.busy === "enable" ? I18n.t("Ağ taranıyor…")
          : page.shares.failed ? I18n.t("Yapılamadı")
          : !page.shares.on ? I18n.t("Kapalı: yerel ağ taranmıyor")
          : page.ago(page.shares.lastScan)
        detailColor: page.shares.failed && !page.shares.busy ? Theme.red : Theme.secondary
        IslandButton {
          anchors.verticalCenter: parent.verticalCenter
          visible: page.shares.on
          size: 34
          icon: "restart"
          enabled2: page.shares.busy === ""
          accessibleName: I18n.t("Şimdi tara")
          onClicked: page.shares.rescan()
        }
        Switch {
          anchors.verticalCenter: parent.verticalCenter
          on: page.shares.busy === "enable" || (page.shares.on && page.shares.busy !== "disable")
          busy: page.shares.busy !== ""
          accessibleName: I18n.t("Ağ paylaşımları")
          onToggled: page.shares.toggle()
        }
      }

      Label {
        width: parent.width
        leftPadding: 38
        visible: page.shares.on && page.shares.busy === "" && page.shares.count === 0 && page.shares.lastScan > 0
        text: I18n.t("Bu ağda paylaşım bulunamadı")
        font.pixelSize: 13
        color: Theme.tertiary
      }
      Label {
        width: parent.width
        leftPadding: 38
        visible: page.shares.on && !page.shares.avahi
        text: I18n.t("avahi-daemon çalışmıyor: bazı cihazlar görünmez")
        font.pixelSize: 12
        color: Theme.orange
      }

      ListView {
        id: sharesList
        width: parent.width
        height: Math.min(contentHeight, 232)
        visible: page.shares.on && page.shares.count > 0
        clip: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        spacing: 2
        model: {
          var rows = []
          page.shares.groups.forEach(g => {
            rows.push({ head: true, text: g.host, sub: g.address, url: "", root: false })
            g.shares.forEach(s => rows.push({ head: false, text: s.root ? I18n.t("Bilgisayarı aç") : s.label, sub: s.root ? I18n.t("Giriş isteyebilir") : "", url: s.url, root: s.root }))
          })
          return rows
        }
        ListWheel { list: sharesList }
        delegate: Item {
          id: row
          required property var modelData
          width: sharesList.width
          height: modelData.head ? 28 : 38
          activeFocusOnTab: !modelData.head
          function go() { if (!modelData.head) { page.shares.open(modelData.url); page.island.collapse() } }

          Label {
            visible: row.modelData.head
            anchors.left: parent.left
            anchors.leftMargin: 6
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 4
            width: parent.width - 12
            text: row.modelData.text + (row.modelData.sub && row.modelData.sub !== row.modelData.text ? "  ·  " + row.modelData.sub : "")
            font.pixelSize: 12
            strong: true
            color: Theme.secondary
          }
          Rectangle {
            visible: !row.modelData.head
            anchors.fill: parent
            radius: 14
            color: rowMouse.pressed ? Theme.fillPressed : rowMouse.containsMouse ? Theme.fillHover : Theme.fill
            border.width: row.activeFocus ? 2 : 0
            border.color: Theme.focusRing
            Icon {
              id: rowIcon
              x: 12
              anchors.verticalCenter: parent.verticalCenter
              name: row.modelData.root ? "server" : "folder"
              size: 17
              color: Theme.secondary
            }
            Label {
              anchors.left: rowIcon.right
              anchors.leftMargin: 10
              anchors.right: rowSub.left
              anchors.rightMargin: 8
              anchors.verticalCenter: parent.verticalCenter
              text: row.modelData.text
              font.pixelSize: 14
            }
            Label {
              id: rowSub
              anchors.right: parent.right
              anchors.rightMargin: 12
              anchors.verticalCenter: parent.verticalCenter
              text: row.modelData.sub
              font.pixelSize: 12
              color: Theme.tertiary
            }
            MouseArea { id: rowMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: row.go() }
          }
          Keys.onPressed: event => {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) { row.go(); event.accepted = true }
          }
          Accessible.role: modelData.head ? Accessible.StaticText : Accessible.Button
          Accessible.name: modelData.text
          Accessible.onPressAction: row.go()
        }
      }
    }
  }
}
