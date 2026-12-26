import QtQuick
import QtQuick.Layouts
import qs.Ui
import qs.Commons

BentoCard {
  id: card
  required property var root
  property real targetY: 0
  property bool layoutAnimReady: false

  readonly property var state: card.root.updatesState || ({ ok: false, repo: [], aur: [], total: 0 })
  readonly property int repoCount: (card.state.repo || []).length
  readonly property int aurCount: (card.state.aur || []).length
  readonly property string names: {
    var all = []
    var r = card.state.repo || []
    var a = card.state.aur || []
    for (var i = 0; i < r.length && i < 3; i++) all.push(r[i].name)
    for (var j = 0; j < a.length && j < 3; j++) all.push(a[j].name)
    return all.join(" · ")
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
      title: card.root.tr("updates.header")
      summary: card.root.updatesBusy
        ? card.root.tr("updates.checking")
        : (card.root.updatesTotal > 0 ? card.root.tr("updates.count", card.root.updatesTotal) : card.root.tr("updates.none"))
      onClicked: card.root.refreshUpdates(true)
    }

    RowLayout {
      width: parent.width - Style.space(4)
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Style.space(8)

      Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: card.root.tr("updates.breakdown", card.repoCount, card.aurCount)
        color: card.theme.dimFg
        font.family: card.theme.uiFontFamily
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
      }

      PillButton {
        theme: card.theme
        text: card.root.tr("updates.updateAll")
        active: card.root.updatesTotal > 0
        onClicked: card.root.startSystemUpdate()
      }
    }

    Text {
      visible: card.names !== ""
      width: parent.width
      textFormat: Text.PlainText
      text: card.names
      color: card.theme.subtleFg
      font.family: card.theme.fontFamily
      font.pixelSize: Style.font.caption - 1
      elide: Text.ElideRight
    }
  }
}
