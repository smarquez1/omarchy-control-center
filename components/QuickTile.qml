import QtQuick
import QtQuick.Layouts
import qs.Commons

// Compact quick-settings tile with an optional independent icon action.
Rectangle {
  id: tile
  required property var theme
  property string iconText: ""
  property url iconSource: ""
  property string title: ""
  property string subtitle: ""
  property string trailingText: ""
  property color trailingColor: theme.fg
  property bool active: false
  property bool urgent: false
  property bool clickable: true
  property bool iconInteractive: false
  property bool hasChevron: false
  signal clicked()
  signal iconClicked()

  implicitWidth: Style.space(160)
  implicitHeight: Style.space(54)
  height: implicitHeight
  radius: Math.min(theme.radius, height / 2)
  color: active
    ? (tileMouse.pressed ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.24) : theme.cardActiveFill)
    : (tileHover.hovered && clickable ? theme.cardHoverFill : theme.cardFill)
  border.width: 1
  border.color: active || (tileHover.hovered && clickable) ? theme.cardHoverBorder : theme.cardBorder

  Behavior on color { ColorAnimation { duration: Style.duration(130) } }
  Behavior on border.color { ColorAnimation { duration: Style.duration(130) } }

  Rectangle {
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.topMargin: 1
    anchors.leftMargin: Math.max(1, parent.radius * 0.65)
    anchors.rightMargin: Math.max(1, parent.radius * 0.65)
    height: 1
    color: Qt.rgba(1, 1, 1, 0.05)
  }

  RowLayout {
    anchors.fill: parent
    anchors.leftMargin: Style.space(8)
    anchors.rightMargin: Style.space(10)
    spacing: Style.space(8)
    opacity: tileMouse.pressed ? 0.78 : 1.0

    Behavior on opacity { NumberAnimation { duration: Style.duration(80) } }

    IconBadge {
      theme: tile.theme
      size: Style.space(32)
      iconText: tile.iconText
      iconSource: tile.iconSource
      active: tile.active
      urgent: tile.urgent
      interactive: tile.iconInteractive && tile.clickable
      Layout.alignment: Qt.AlignVCenter
      onClicked: tile.iconClicked()
    }

    Column {
      Layout.fillWidth: true
      Layout.alignment: Qt.AlignVCenter
      spacing: 0

      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: tile.title
        color: tile.theme.fg
        font.family: tile.theme.uiFontFamily
        font.pixelSize: Style.font.bodySmall
        font.weight: Font.DemiBold
        elide: Text.ElideRight
      }

      Text {
        visible: tile.subtitle !== ""
        width: parent.width
        height: visible ? implicitHeight : 0
        textFormat: Text.PlainText
        text: tile.subtitle
        color: tile.urgent ? tile.theme.urgent : (tile.active ? tile.theme.accent : tile.theme.dimFg)
        font.family: tile.theme.uiFontFamily
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
      }
    }

    Text {
      visible: tile.trailingText !== ""
      textFormat: Text.PlainText
      text: tile.trailingText
      color: tile.trailingColor
      font.family: tile.theme.fontFamily
      font.pixelSize: Style.font.caption
      font.weight: Font.DemiBold
      Layout.alignment: Qt.AlignVCenter
    }

    Text {
      visible: tile.hasChevron
      textFormat: Text.PlainText
      text: "󰅂"
      color: tileHover.hovered ? tile.theme.accent : tile.theme.dimFg
      font.family: tile.theme.fontFamily
      font.pixelSize: Style.font.body
      Layout.alignment: Qt.AlignVCenter
    }
  }

  HoverHandler { id: tileHover }

  MouseArea {
    id: tileMouse
    anchors.fill: parent
    anchors.leftMargin: tile.iconInteractive ? Style.space(46) : 0
    enabled: tile.clickable
    hoverEnabled: tile.clickable
    cursorShape: tile.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
    onClicked: tile.clicked()
  }
}
