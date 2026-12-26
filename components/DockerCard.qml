import QtQuick
import QtQuick.Layouts
import qs.Ui
import qs.Commons

BentoCard {
  id: card
  required property var root
  property real targetY: 0
  property bool layoutAnimReady: false

  readonly property var state: card.root.dockerState || ({ ok: false, error: "", containers: [] })
  readonly property var containers: card.state.containers || []
  readonly property int runningCount: {
    var n = 0
    for (var i = 0; i < containers.length; i++) if (containers[i].state === "running") n++
    return n
  }
  readonly property var visibleRows: {
    var out = []
    for (var i = 0; i < containers.length && out.length < 6; i++) {
      var c = containers[i]
      if (c.state === "running" || !/^dockerconfig-/.test(String(c.name))) out.push(c)
    }
    return out
  }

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
      title: "DOCKER"
      summary: card.state.ok
        ? card.root.tr("docker.summary", card.runningCount, card.containers.length)
        : card.root.tr("docker.error")
      onClicked: card.root.refreshDocker()
    }

    Text {
      visible: !card.state.ok && card.state.error !== ""
      width: parent.width
      textFormat: Text.PlainText
      text: card.state.error
      color: card.theme.urgent
      font.family: card.theme.uiFontFamily
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
    }

    Repeater {
      model: card.visibleRows
      delegate: RowLayout {
        required property var modelData
        width: col.width - Style.space(4)
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Style.space(6)

        Rectangle {
          width: Style.space(7)
          height: Style.space(7)
          radius: width / 2
          color: modelData.state === "running" ? card.theme.accent : card.theme.subtleFg
          Layout.alignment: Qt.AlignVCenter
        }

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: modelData.name
          color: card.theme.fg
          font.family: card.theme.uiFontFamily
          font.pixelSize: Style.font.bodySmall
          elide: Text.ElideRight
          Layout.alignment: Qt.AlignVCenter
        }

        Text {
          textFormat: Text.PlainText
          text: modelData.state
          color: card.theme.dimFg
          font.family: card.theme.fontFamily
          font.pixelSize: Style.font.caption - 1
          Layout.alignment: Qt.AlignVCenter
        }

        IconBadge {
          theme: card.theme
          size: Style.space(22)
          ghost: true
          iconText: modelData.state === "running"
            ? String.fromCodePoint(0xF04DB)
            : String.fromCodePoint(0xF040A)
          onClicked: card.root.dockerAction(modelData.state === "running" ? "stop" : "start", modelData.name)
        }
      }
    }
  }
}
