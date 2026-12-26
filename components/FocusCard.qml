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
      title: card.root.tr("focus.header")
      summary: card.root.activeFocusProfile !== ""
        ? card.root.tr("focus.active", card.root.activeFocusProfile)
        : card.root.tr("focus.custom")
      clickable: false
    }

    Flow {
      width: parent.width - Style.space(4)
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Style.space(6)

      Repeater {
        model: card.root.focusProfiles
        delegate: PillButton {
          required property var modelData
          theme: card.theme
          text: modelData.label
          active: card.root.activeFocusProfile === modelData.key
          onClicked: card.root.setFocusProfile(modelData.key)
        }
      }
    }
  }
}
