import QtQuick
import QtQuick.Layouts
import qs.Ui
import qs.Commons

BentoCard {
  id: card
  required property var root
  property real targetY: 0
  property bool layoutAnimReady: false

  readonly property var state: card.root.haState || ({ ok: false, error: "", entities: [] })
  readonly property var entities: (card.state.entities || []).slice(0, 10)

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
      title: card.root.tr("ha.header")
      summary: card.state.ok
        ? card.root.tr("ha.count", card.entities.length)
        : (card.state.error === "missing-token" ? card.root.tr("ha.noToken") : card.root.tr("ha.error"))
      onClicked: card.root.refreshHomeAssistant()
    }

    Text {
      visible: !card.state.ok
      width: parent.width
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      text: card.state.error === "missing-token"
        ? card.root.tr("ha.tokenHint")
        : (card.state.error !== "" ? card.state.error : card.root.tr("ha.error"))
      color: card.theme.dimFg
      font.family: card.theme.uiFontFamily
      font.pixelSize: Style.font.caption
    }

    Flow {
      visible: card.entities.length > 0
      width: parent.width - Style.space(4)
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Style.space(6)

      Repeater {
        model: card.entities
        delegate: PillButton {
          required property var modelData
          theme: card.theme
          text: modelData.name
          active: modelData.state === "on"
          onClicked: card.root.toggleHomeAssistant(modelData.entity_id)
        }
      }
    }
  }
}
