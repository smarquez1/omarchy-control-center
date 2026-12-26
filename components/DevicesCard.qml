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
    spacing: Style.space(4)

    CardHeader {
      theme: card.theme
      title: card.root.tr("devices.header")
      summary: card.root.tr("devices.count", card.root.deviceBatteryRows.length)
      onClicked: card.root.navigateTo("devices")
    }

    Repeater {
      model: card.root.deviceBatteryRows
      delegate: Rectangle {
        required property var modelData
        width: col.width
        height: Style.space(26)
        radius: Math.min(card.theme.radius, Style.space(4))
        color: rowMouse.containsMouse ? card.theme.cardHoverFill : "transparent"

        RowLayout {
          anchors.fill: parent
          anchors.leftMargin: Style.space(4)
          anchors.rightMargin: Style.space(4)
          spacing: Style.space(6)

          Text {
            textFormat: Text.PlainText
            text: modelData.glyph || ""
            color: modelData.connected ? card.theme.fg : card.theme.subtleFg
            font.family: card.theme.fontFamily
            font.pixelSize: Style.font.bodySmall
            Layout.alignment: Qt.AlignVCenter
          }

          Column {
            Layout.fillWidth: true
            spacing: 0

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: modelData.name
              color: modelData.connected ? card.theme.fg : card.theme.dimFg
              font.family: card.theme.uiFontFamily
              font.pixelSize: Style.font.bodySmall
              font.weight: Font.Medium
              elide: Text.ElideRight
            }

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: modelData.status
              color: card.theme.subtleFg
              font.family: card.theme.uiFontFamily
              font.pixelSize: Style.font.caption - 1
              elide: Text.ElideRight
            }
          }

          Text {
            visible: modelData.percent >= 0
            textFormat: Text.PlainText
            text: modelData.percent >= 0 ? (modelData.percent + "%") : ""
            color: modelData.percent >= 0 && modelData.percent <= 20 ? card.theme.urgent : card.theme.fg
            font.family: card.theme.fontFamily
            font.pixelSize: Style.font.caption
            font.weight: Font.DemiBold
            Layout.alignment: Qt.AlignVCenter
          }
        }

        MouseArea {
          id: rowMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (modelData.kind === "laptop") card.root.navigateTo("system")
            else if (modelData.target !== "") card.root.navigateTo("devices")
            else card.root.navigateTo("bluetooth")
          }
        }
      }
    }
  }
}
