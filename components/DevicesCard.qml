import QtQuick
import qs.Ui
import qs.Commons

Item {
  id: card
  required property var root
  required property var theme
  property real targetY: 0
  property bool layoutAnimReady: false

  readonly property var tileRows: {
    var rows = (card.root.deviceBatteryRows || []).slice()
    if (card.root.wave3SyncState.available) {
      rows.push({
        key: "wave3",
        name: "Elgato Wave 3",
        glyph: card.root.wave3SyncState.muted
          ? String.fromCodePoint(0xF036D)
          : String.fromCodePoint(0xF036C),
        percent: -1,
        connected: true,
        kind: "wave3",
        target: "",
        status: card.root.wave3SyncState.muted
          ? card.root.tr("wave3.muted")
          : card.root.tr("wave3.unmuted"),
        urgent: card.root.wave3SyncState.muted
      })
    }
    return rows
  }

  y: targetY
  width: parent ? parent.width : Style.space(380)
  implicitHeight: col.implicitHeight
  height: implicitHeight
  Behavior on y { enabled: card.layoutAnimReady; NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

  Column {
    id: col
    width: parent.width
    spacing: Style.space(6)

    CardHeader {
      theme: card.theme
      title: card.root.tr("devices.header")
      summary: card.root.tr("devices.count", card.root.connectedDeviceCount)
      onClicked: card.root.navigateTo("devices")
    }

    Grid {
      id: deviceGrid
      width: parent.width
      height: implicitHeight
      columns: 2
      rowSpacing: Style.space(8)
      columnSpacing: Style.space(8)

      Repeater {
        model: card.tileRows
        delegate: QuickTile {
          required property var modelData
          theme: card.theme
          width: card.tileRows.length === 1
            ? deviceGrid.width
            : Math.floor((deviceGrid.width - deviceGrid.columnSpacing) / 2)
          iconText: modelData.glyph || ""
          title: modelData.name
          subtitle: modelData.status
          active: modelData.kind === "wave3" ? !card.root.wave3SyncState.muted : modelData.connected
          urgent: !!modelData.urgent
          trailingText: modelData.percent >= 0 ? (modelData.percent + "%") : ""
          trailingColor: modelData.percent >= 0 && modelData.percent <= 20 ? card.theme.urgent : card.theme.fg
          onClicked: {
            if (modelData.kind === "laptop") card.root.navigateTo("system")
            else if (modelData.kind === "wave3" || modelData.target !== "") card.root.navigateTo("devices")
            else card.root.navigateTo("bluetooth")
          }
        }
      }
    }
  }
}
