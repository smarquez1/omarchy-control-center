import QtQuick
import QtQuick.Layouts
import qs.Ui
import qs.Commons

BentoCard {
  id: card
  required property var root
  property real targetY: 0
  property bool layoutAnimReady: false

  readonly property var items: (card.root.clipboardHistory || []).slice(0, 4)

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
      title: card.root.tr("clipboard.header")
      summary: card.root.clipboardHistory.length > 0
        ? card.root.tr("clipboard.count", card.root.clipboardHistory.length)
        : card.root.tr("clipboard.empty")
      clickable: false
    }

    Repeater {
      model: card.items
      delegate: Rectangle {
        required property string modelData
        required property int index
        width: col.width
        height: Style.space(26)
        radius: Math.min(card.theme.radius, Style.space(4))
        color: clipMouse.containsMouse ? card.theme.cardHoverFill : "transparent"

        RowLayout {
          anchors.fill: parent
          anchors.leftMargin: Style.space(4)
          anchors.rightMargin: Style.space(4)
          spacing: Style.space(6)

          Text {
            textFormat: Text.PlainText
            text: String.fromCodePoint(0xF018F)
            color: card.theme.subtleFg
            font.family: card.theme.fontFamily
            font.pixelSize: Style.font.caption
            Layout.alignment: Qt.AlignVCenter
          }

          Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: String(modelData).replace(/\s+/g, " ")
            color: card.theme.fg
            font.family: card.theme.uiFontFamily
            font.pixelSize: Style.font.bodySmall
            elide: Text.ElideRight
            Layout.alignment: Qt.AlignVCenter
          }
        }

        MouseArea {
          id: clipMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: card.root.copyClipboardIndex(index)
        }
      }
    }

    PillButton {
      visible: card.root.clipboardHistory.length > 0
      theme: card.theme
      text: card.root.tr("clipboard.clear")
      onClicked: card.root.clearClipboardHistory()
    }
  }
}
