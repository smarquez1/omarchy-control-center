import QtQuick
import QtQuick.Layouts
import qs.Ui
import qs.Commons

BentoCard {
  id: card
  required property var root
  property real targetY: 0
  property bool layoutAnimReady: false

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
      title: card.root.tr("mini.header")
      summary: card.root.formatDay(card.root.clockNowMs)
      clickable: false
    }

    Row {
      width: parent.width - Style.space(4)
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Style.space(6)
      readonly property real tileW: Math.floor((width - spacing * 2) / 3)

      Rectangle {
        width: parent.tileW
        height: Style.space(52)
        radius: Math.min(card.theme.radius, Style.space(4))
        color: Qt.rgba(card.theme.fg.r, card.theme.fg.g, card.theme.fg.b, 0.04)
        border.width: 1
        border.color: card.theme.cardBorder

        Column {
          anchors.centerIn: parent
          spacing: Style.space(2)
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            text: card.root.formatClock(card.root.clockNowMs)
            color: card.theme.fg
            font.family: card.theme.fontFamily
            font.pixelSize: Style.font.title
            font.weight: Font.DemiBold
          }
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            text: card.root.tr("mini.clock")
            color: card.theme.dimFg
            font.family: card.theme.uiFontFamily
            font.pixelSize: Style.font.caption - 1
          }
        }
      }

      Rectangle {
        width: parent.tileW
        height: Style.space(52)
        radius: Math.min(card.theme.radius, Style.space(4))
        color: Qt.rgba(card.theme.fg.r, card.theme.fg.g, card.theme.fg.b, 0.04)
        border.width: 1
        border.color: card.theme.cardBorder

        Column {
          anchors.centerIn: parent
          spacing: Style.space(2)
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            text: card.root.sysMetrics && card.root.sysMetrics.uptime ? String(card.root.sysMetrics.uptime) : "—"
            color: card.theme.fg
            font.family: card.theme.fontFamily
            font.pixelSize: Style.font.title
            font.weight: Font.DemiBold
          }
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            text: card.root.tr("mini.uptime")
            color: card.theme.dimFg
            font.family: card.theme.uiFontFamily
            font.pixelSize: Style.font.caption - 1
          }
        }
      }

      Rectangle {
        width: parent.tileW
        height: Style.space(52)
        radius: Math.min(card.theme.radius, Style.space(4))
        color: Qt.rgba(card.theme.fg.r, card.theme.fg.g, card.theme.fg.b, 0.04)
        border.width: 1
        border.color: card.theme.cardBorder

        Column {
          anchors.centerIn: parent
          spacing: Style.space(2)
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            text: card.root.lsRunning ? String(card.root.lsPeers.length) : "—"
            color: card.root.lsRunning ? card.theme.accent : card.theme.fg
            font.family: card.theme.fontFamily
            font.pixelSize: Style.font.title
            font.weight: Font.DemiBold
          }
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            text: card.root.tr("mini.localsend")
            color: card.theme.dimFg
            font.family: card.theme.uiFontFamily
            font.pixelSize: Style.font.caption - 1
          }
        }
      }
    }
  }
}
