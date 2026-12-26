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
      title: card.root.tr("weather.header")
      summary: {
        var d = card.root.weatherData
        if (d) {
          var parts = []
          if (d.location) parts.push(d.location)
          if (d.high !== null && d.low !== null) parts.push(card.root.tr("weather.highLow", d.high, d.low))
          return parts.length > 0 ? parts.join(" · ") : card.root.tr("weather.tapRefresh")
        }
        if (card.root.weatherLoading) return card.root.tr("weather.loading")
        return card.root.tr("weather.tapToLoad")
      }
      onClicked: card.root.refreshWeather(true)
    }

    RowLayout {
      width: parent.width - Style.space(4)
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Style.space(10)

      IconBadge {
        theme: card.theme
        Layout.alignment: Qt.AlignVCenter
        size: Style.space(38)
        iconText: card.root.weatherGlyph(card.root.weatherData ? card.root.weatherData.code : "")
        active: true
        interactive: false
      }

      Column {
        Layout.fillWidth: true
        spacing: Style.space(2)

        RowLayout {
          width: parent.width
          spacing: Style.space(6)

          Text {
            textFormat: Text.PlainText
            text: card.root.weatherData ? (card.root.weatherData.temp + "°") : "—"
            color: card.theme.fg
            font.family: card.theme.fontFamily
            font.pixelSize: Style.font.heading
            font.weight: Font.DemiBold
            Layout.alignment: Qt.AlignVCenter
          }

          Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: card.root.weatherData
              ? card.root.weatherData.desc
              : (card.root.weatherError !== "" ? card.root.tr("weather.unavailable")
                : (card.root.weatherLoading ? card.root.tr("weather.loading") : card.root.tr("weather.tapToLoad")))
            color: card.theme.dimFg
            font.family: card.theme.uiFontFamily
            font.pixelSize: Style.font.bodySmall
            elide: Text.ElideRight
            Layout.alignment: Qt.AlignVCenter
          }
        }

        Text {
          visible: !!card.root.weatherData
          width: parent.width
          textFormat: Text.PlainText
          text: card.root.weatherData
            ? card.root.tr("weather.details", card.root.weatherData.feels, card.root.weatherData.humidity, card.root.weatherData.wind)
            : ""
          color: card.theme.dimFg
          font.family: card.theme.uiFontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }
      }
    }
  }
}
