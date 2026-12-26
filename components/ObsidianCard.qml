import QtQuick
import QtQuick.Controls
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
      title: card.root.tr("obsidian.header")
      summary: card.root.obsidianInboxPath
      clickable: false
    }

    RowLayout {
      width: parent.width - Style.space(4)
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Style.space(6)

      TextField {
        id: noteField
        Layout.fillWidth: true
        height: Style.space(30)
        placeholderText: card.root.tr("obsidian.placeholder")
        color: card.theme.fg
        placeholderTextColor: card.theme.subtleFg
        font.family: card.theme.uiFontFamily
        font.pixelSize: Style.font.bodySmall
        verticalAlignment: TextInput.AlignVCenter
        selectByMouse: true
        background: Rectangle {
          color: Qt.rgba(0, 0, 0, 0.25)
          radius: Math.min(card.theme.radius, Style.space(4))
          border.width: 1
          border.color: noteField.activeFocus ? card.theme.accent : card.theme.cardBorder
        }
        onActiveFocusChanged: card.root.widgetTextInputFocused = activeFocus
        onAccepted: {
          if (text.trim() !== "") {
            card.root.addObsidianNote(text)
            text = ""
          }
        }
      }

      PillButton {
        theme: card.theme
        text: card.root.obsidianBusy ? "…" : card.root.tr("obsidian.add")
        active: noteField.text.trim() !== ""
        onClicked: {
          if (noteField.text.trim() !== "") {
            card.root.addObsidianNote(noteField.text)
            noteField.text = ""
          }
        }
      }
    }

    Text {
      visible: card.root.obsidianLastResult !== ""
      width: parent.width
      textFormat: Text.PlainText
      text: card.root.obsidianLastResult
      color: card.root.obsidianLastOk ? card.theme.accent : card.theme.urgent
      font.family: card.theme.uiFontFamily
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
    }
  }
}
