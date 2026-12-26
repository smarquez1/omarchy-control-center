import QtQuick
import QtQuick.Layouts
import qs.Ui
import qs.Commons

BentoCard {
  id: card
  required property var root
  property real targetY: 0
  property bool layoutAnimReady: false

  readonly property var state: card.root.tailscaleState || ({ ok: false, error: "", state: "", running: false, hostname: "", ips: [], peers: [] })
  readonly property var onlinePeers: {
    var out = []
    var peers = card.state.peers || []
    for (var i = 0; i < peers.length && out.length < 6; i++) {
      if (peers[i].online) out.push(peers[i])
    }
    return out
  }
  readonly property string ipText: {
    var ips = card.state.ips || []
    return ips.length > 0 ? String(ips[0]) : ""
  }

  y: targetY
  width: parent ? parent.width : Style.space(380)
  implicitHeight: col.implicitHeight + Style.space(16)
  padding: Style.space(8)
  Behavior on y { enabled: card.layoutAnimReady; NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

  Column {
    id: col
    width: parent.width
    spacing: Style.space(6)

    CardHeader {
      theme: card.theme
      title: "TAILSCALE"
      summary: card.state.ok
        ? (card.state.running ? (card.state.hostname + (card.ipText !== "" ? " · " + card.ipText : "")) : card.state.state)
        : card.root.tr("tailscale.error")
      onClicked: card.root.refreshTailscale()
    }

    RowLayout {
      width: parent.width - Style.space(4)
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Style.space(6)

      IconBadge {
        theme: card.theme
        size: Style.space(26)
        iconText: String.fromCodePoint(0xF015F)
        active: card.state.running
        interactive: false
      }

      Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: card.state.ok
          ? card.root.tr("tailscale.peers", card.onlinePeers.length, (card.state.peers || []).length)
          : (card.state.error !== "" ? card.state.error : card.root.tr("tailscale.error"))
        color: card.theme.dimFg
        font.family: card.theme.uiFontFamily
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
      }

      PillButton {
        theme: card.theme
        text: card.state.running ? card.root.tr("tailscale.down") : card.root.tr("tailscale.up")
        active: !card.state.running
        onClicked: card.root.setTailscaleRunning(!card.state.running)
      }
    }

    Column {
      visible: card.onlinePeers.length > 0
      width: parent.width
      spacing: Style.space(4)

      Text {
        textFormat: Text.PlainText
        text: card.root.tr("tailscale.taildrop")
        color: card.theme.subtleFg
        font.family: card.theme.uiFontFamily
        font.pixelSize: Style.font.caption - 1
      }

      Flow {
        width: parent.width
        spacing: Style.space(6)

        Repeater {
          model: card.onlinePeers
          delegate: PillButton {
            required property var modelData
            theme: card.theme
            text: modelData.hostname
            active: false
            onClicked: card.root.taildropSend(modelData.hostname)
          }
        }
      }
    }
  }
}
