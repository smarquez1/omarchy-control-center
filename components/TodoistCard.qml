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

  readonly property var state: card.root.todoistState || ({ ok: false, error: "", tasks: [] })
  readonly property var tasks: (card.state.tasks || []).slice(0, 5)

  // Todoist priority palette: 4 = P1 red, 3 = P2 orange, 2 = P3 blue, 1 = none.
  function priorityColor(p) {
    var n = Number(p) || 1
    if (n >= 4) return "#e44332"
    if (n === 3) return "#eb8909"
    if (n === 2) return "#246fe0"
    return card.theme.subtleFg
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
      title: card.root.tr("todoist.header")
      summary: {
        if (card.root.todoistBusy && card.tasks.length === 0) return card.root.tr("todoist.loading")
        if (card.state.ok) return card.tasks.length > 0 ? card.root.tr("todoist.count", card.tasks.length) : card.root.tr("todoist.none")
        if (card.state.error === "missing-token") return card.root.tr("todoist.noToken")
        return card.root.tr("todoist.error")
      }
      onClicked: card.root.openTodoistApp()
    }

    Text {
      visible: !card.state.ok && card.state.error === "missing-token"
      width: parent.width
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      text: card.root.tr("todoist.tokenHint")
      color: card.theme.dimFg
      font.family: card.theme.uiFontFamily
      font.pixelSize: Style.font.caption
    }

    Text {
      visible: !card.state.ok && card.state.error !== "" && card.state.error !== "missing-token"
      width: parent.width
      textFormat: Text.PlainText
      text: card.state.error
      color: card.theme.urgent
      font.family: card.theme.uiFontFamily
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
    }

    RowLayout {
      width: parent.width - Style.space(4)
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Style.space(6)

      TextField {
        id: taskField
        Layout.fillWidth: true
        height: Style.space(30)
        placeholderText: card.root.tr("todoist.placeholder")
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
          border.color: taskField.activeFocus ? card.theme.accent : card.theme.cardBorder
        }
        onActiveFocusChanged: card.root.widgetTextInputFocused = activeFocus
        onAccepted: {
          if (text.trim() !== "") {
            card.root.todoistAdd(text)
            text = ""
          }
        }
      }

      PillButton {
        theme: card.theme
        text: card.root.todoistMutating ? "…" : card.root.tr("todoist.add")
        active: taskField.text.trim() !== ""
        onClicked: {
          if (taskField.text.trim() !== "") {
            card.root.todoistAdd(taskField.text)
            taskField.text = ""
          }
        }
      }
    }

    Text {
      visible: card.root.todoistActionMsg !== ""
      width: parent.width
      textFormat: Text.PlainText
      text: card.root.todoistActionMsg
      color: card.theme.urgent
      font.family: card.theme.uiFontFamily
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
    }

    Repeater {
      model: card.tasks
      delegate: RowLayout {
        required property var modelData
        width: col.width - Style.space(4)
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Style.space(6)

        IconBadge {
          theme: card.theme
          size: Style.space(20)
          iconText: String.fromCodePoint(0xF0131)
          ghost: true
          onClicked: card.root.todoistClose(modelData.id)
        }

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: modelData.content
          color: card.theme.fg
          font.family: card.theme.uiFontFamily
          font.pixelSize: Style.font.bodySmall
          elide: Text.ElideRight
          Layout.alignment: Qt.AlignVCenter
        }

        Text {
          visible: Number(modelData.priority || 1) > 1
          textFormat: Text.PlainText
          text: String.fromCodePoint(0xF023B)
          color: card.priorityColor(modelData.priority)
          font.family: card.theme.fontFamily
          font.pixelSize: Style.font.caption
          Layout.alignment: Qt.AlignVCenter
        }

        Text {
          visible: modelData.time !== "" || modelData.overdue
          textFormat: Text.PlainText
          text: modelData.overdue ? card.root.tr("todoist.overdue") : modelData.time
          color: modelData.overdue ? card.theme.urgent : card.theme.dimFg
          font.family: card.theme.fontFamily
          font.pixelSize: Style.font.caption - 1
          Layout.alignment: Qt.AlignVCenter
        }
      }
    }
  }
}
