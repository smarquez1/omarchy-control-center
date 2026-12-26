import QtQuick
import QtQuick.Layouts
import qs.Ui
import qs.Commons

BentoCard {
  id: card
  required property var root
  property real targetY: 0
  property bool layoutAnimReady: false

  readonly property var historyText: {
    var h = card.root.timerHistory || []
    var parts = []
    for (var i = 0; i < h.length && i < 4; i++) parts.push(h[i].minutes + "m")
    return parts.join(" · ")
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
      title: card.root.tr("timer.header")
      summary: card.root.timerRunning
        ? card.root.tr("timer.running", card.root.timerPresetLabel(card.root.timerPreset))
        : (card.root.timerRemaining < card.root.timerTotal ? card.root.tr("timer.paused") : card.root.tr("timer.ready"))
      clickable: false
    }

    RowLayout {
      width: parent.width - Style.space(4)
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Style.space(8)

      IconBadge {
        theme: card.theme
        size: Style.space(28)
        iconText: String.fromCodePoint(0xF13AB)
        active: card.root.timerRunning
        interactive: false
      }

      Text {
        textFormat: Text.PlainText
        text: card.root.timerClock
        color: card.theme.fg
        font.family: card.theme.fontFamily
        font.pixelSize: Style.font.heading + 2
        font.weight: Font.DemiBold
        Layout.alignment: Qt.AlignVCenter
      }

      Item { Layout.fillWidth: true }

      IconBadge {
        theme: card.theme
        size: Style.space(28)
        iconText: card.root.timerRunning ? String.fromCodePoint(0xF03E4) : String.fromCodePoint(0xF040A)
        active: card.root.timerRunning
        onClicked: card.root.timerToggle()
      }

      IconBadge {
        theme: card.theme
        size: Style.space(28)
        iconText: String.fromCodePoint(0xF0709)
        ghost: true
        onClicked: card.root.timerReset()
      }
    }

    SegmentedPills {
      theme: card.theme
      width: parent.width - Style.space(4)
      anchors.horizontalCenter: parent.horizontalCenter
      itemHeight: Style.space(26)
      items: card.root.timerPresetItems
      currentValue: card.root.timerPreset
      onSelected: function(idx, val) { card.root.timerSelectPreset(String(val)) }
    }

    RowLayout {
      width: parent.width - Style.space(4)
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Style.space(6)

      Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: card.root.tr("timer.duration", card.root.timerPresetMinutes(card.root.timerPreset))
        color: card.theme.dimFg
        font.family: card.theme.uiFontFamily
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
      }

      IconBadge {
        theme: card.theme
        size: Style.space(22)
        iconText: "−"
        ghost: true
        interactive: !card.root.timerRunning
        opacity: card.root.timerRunning ? 0.35 : 1.0
        onClicked: card.root.timerAdjustPreset(-1)
      }

      IconBadge {
        theme: card.theme
        size: Style.space(22)
        iconText: "+"
        ghost: true
        interactive: !card.root.timerRunning
        opacity: card.root.timerRunning ? 0.35 : 1.0
        onClicked: card.root.timerAdjustPreset(1)
      }
    }

    Text {
      visible: card.root.timerHistory.length > 0
      width: parent.width
      textFormat: Text.PlainText
      text: card.root.tr("timer.history", card.historyText)
      color: card.theme.subtleFg
      font.family: card.theme.uiFontFamily
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
    }
  }
}
