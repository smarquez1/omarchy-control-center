import QtQuick
import QtQuick.Layouts
import qs.Ui
import qs.Commons
import Quickshell.Services.UPower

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
      title: card.root.tr("battery.header")
      summary: card.root.batteryPercent + "% · " + card.root.powerLabel(card.root.activePowerProfile)
        + (card.root.batteryCharging ? " · " + card.root.tr("battery.charging")
          : (UPower.onBattery ? " · " + card.root.tr("battery.onBattery") : ""))
      onClicked: card.root.navigateTo("system")
    }

    RowLayout {
      width: parent.width - Style.space(4)
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Style.space(8)

      IconBadge {
        theme: card.theme
        size: Style.space(28)
        iconText: card.root.batteryGlyph(card.root.batteryPercent, card.root.batteryCharging)
        active: card.root.batteryCharging || card.root.batteryPercent >= 50
        interactive: false
      }

      Rectangle {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
        height: Style.space(8)
        radius: Math.min(card.theme.radius, height / 2)
        color: Qt.rgba(card.theme.fg.r, card.theme.fg.g, card.theme.fg.b, 0.12)
        clip: true

        Rectangle {
          height: parent.height
          width: parent.width * Math.max(0, Math.min(1, card.root.batteryPercent / 100.0))
          radius: parent.radius
          color: card.root.batteryPercent <= 20 ? card.theme.urgent : card.theme.accent
          Behavior on width { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
        }
      }

      Text {
        textFormat: Text.PlainText
        text: card.root.batteryPercent + "%"
        color: card.theme.fg
        font.family: card.theme.fontFamily
        font.pixelSize: Style.font.bodySmall
        font.weight: Font.DemiBold
        Layout.preferredWidth: Style.space(38)
        horizontalAlignment: Text.AlignRight
      }
    }

    SegmentedPills {
      theme: card.theme
      width: parent.width - Style.space(4)
      anchors.horizontalCenter: parent.horizontalCenter
      itemHeight: Style.space(26)
      items: card.root.powerProfileItems
      currentValue: card.root.activePowerProfile
      onSelected: function(idx, val) { card.root.setPowerProfile(String(val)) }
    }
  }
}
