import QtQuick
import QtQuick.Layouts
import qs.Ui
import qs.Commons

BentoCard {
  id: card
  required property var root
  property real targetY: 0
  property bool layoutAnimReady: false

  readonly property var state: card.root.calendarState || ({ ok: false, events: [], error: "" })
  readonly property var events: {
    var list = card.state.events || []
    return list.slice(0, 5)
  }

  function isToday(ms) {
    var a = new Date(Number(ms))
    var b = new Date()
    return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate()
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
      title: card.root.tr("calendar.header")
      summary: {
        if (card.root.calendarBusy && card.events.length === 0) return card.root.tr("calendar.loading")
        if (card.state.ok) return card.events.length > 0 ? card.root.tr("calendar.count", card.events.length) : card.root.tr("calendar.none")
        if (card.state.error === "not-authenticated" || card.state.error === "missing-tool") return card.root.tr("calendar.notAuth")
        return card.root.tr("calendar.error")
      }
      onClicked: card.root.refreshCalendar(true)
    }

    Text {
      visible: !card.state.ok && !card.root.calendarBusy
      width: parent.width
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      text: (card.state.error === "not-authenticated" || card.state.error === "missing-tool")
        ? card.root.tr("calendar.authHint")
        : (card.state.error !== "" ? card.state.error : card.root.tr("calendar.error"))
      color: card.theme.dimFg
      font.family: card.theme.uiFontFamily
      font.pixelSize: Style.font.caption
    }

    Text {
      visible: card.state.ok && card.events.length === 0 && !card.root.calendarBusy
      width: parent.width
      textFormat: Text.PlainText
      text: card.root.tr("calendar.none")
      color: card.theme.dimFg
      font.family: card.theme.uiFontFamily
      font.pixelSize: Style.font.caption
    }

    Repeater {
      model: card.events
      delegate: RowLayout {
        required property var modelData
        width: col.width - Style.space(4)
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Style.space(8)

        Column {
          Layout.preferredWidth: Style.space(62)
          spacing: 0

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: card.isToday(modelData.startMs) ? card.root.tr("calendar.today") : card.root.formatDay(modelData.startMs)
            color: card.theme.accent
            font.family: card.theme.uiFontFamily
            font.pixelSize: Style.font.caption - 1
            font.weight: Font.Bold
            elide: Text.ElideRight
          }

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: modelData.allDay ? card.root.tr("calendar.allDay") : card.root.formatClock(modelData.startMs)
            color: card.theme.dimFg
            font.family: card.theme.fontFamily
            font.pixelSize: Style.font.caption
          }
        }

        Column {
          Layout.fillWidth: true
          spacing: 0

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: modelData.title
            color: card.theme.fg
            font.family: card.theme.uiFontFamily
            font.pixelSize: Style.font.bodySmall
            font.weight: Font.Medium
            elide: Text.ElideRight
          }

          Text {
            visible: modelData.location !== ""
            width: parent.width
            textFormat: Text.PlainText
            text: modelData.location
            color: card.theme.subtleFg
            font.family: card.theme.uiFontFamily
            font.pixelSize: Style.font.caption - 1
            elide: Text.ElideRight
          }
        }
      }
    }
  }
}
