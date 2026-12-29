import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import "../components"

Flickable {
  id: page
  required property var root
  required property var theme

  width: parent ? parent.width : Style.space(356)
  implicitHeight: Math.min(col.implicitHeight, root.subPageMaxHeight > 0 ? root.subPageMaxHeight : Style.space(560))
  contentWidth: width
  contentHeight: col.implicitHeight
  clip: true
  interactive: true
  boundsBehavior: Flickable.StopAtBounds
  ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
  TouchpadScroll { flickable: page }

  component HeadsetCard: BentoCard {
    id: hc
    required property string target
    readonly property var info: page.root.headsetInfo(hc.target)
    readonly property var modes: hc.info.noiseModes || []
    readonly property string installHint: hc.target === "sony"
      ? "Instalá sony-headphones-linux: yay -S sony-headphones-linux && systemctl --user enable --now sony-headphones.service (o sony-cli)."
      : (hc.target === "airpods"
        ? "Instalá LibrePods y dejá librepods-ctl corriendo para controlar los AirPods."
        : "Instalá nada, nothingctl o eara para controlar los CMF/Nothing.")
    readonly property string statusLine: {
      if (hc.info.connected) return page.root.tr("common.connected")
      if (hc.info.paired) return page.root.tr("devices.disconnected")
      return page.root.tr("devices.notPaired")
    }

    visible: hc.info.connected
    theme: page.theme
    width: parent ? parent.width : Style.space(340)
    implicitHeight: hcCol.implicitHeight + Style.space(20)
    padding: Style.space(10)

    Column {
      id: hcCol
      width: parent.width
      spacing: Style.space(7)

      RowLayout {
        width: parent.width
        spacing: Style.space(8)

        IconBadge {
          theme: page.theme
          size: Style.space(30)
          iconText: String.fromCodePoint(0xF02CB)
          active: hc.info.connected
          interactive: false
        }

        Column {
          Layout.fillWidth: true
          spacing: 1

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: hc.info.name && hc.info.name !== "" ? hc.info.name : hc.info.label
            color: page.theme.fg
            font.family: page.theme.uiFontFamily
            font.pixelSize: Style.font.bodySmall
            font.weight: Font.DemiBold
            elide: Text.ElideRight
          }

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: hc.statusLine + (hc.info.tool ? " · " + hc.info.tool : "")
            color: hc.info.connected ? page.theme.accent : page.theme.dimFg
            font.family: page.theme.uiFontFamily
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
          }
        }

        Text {
          visible: hc.info.battery >= 0
          textFormat: Text.PlainText
          text: hc.info.battery >= 0 ? (hc.info.battery + "%") : ""
          color: hc.info.battery >= 0 && hc.info.battery <= 20 ? page.theme.urgent : page.theme.fg
          font.family: page.theme.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.weight: Font.DemiBold
          Layout.alignment: Qt.AlignVCenter
        }

        IconBadge {
          theme: page.theme
          size: Style.space(24)
          iconText: String.fromCodePoint(0xF0450)
          ghost: true
          onClicked: page.root.refreshHeadsetState(true)
        }
      }

      Text {
        visible: (hc.info.batteryParts || []).length > 0
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        text: {
          var parts = hc.info.batteryParts || []
          var out = []
          for (var i = 0; i < parts.length; i++) out.push(String(parts[i].label) + " " + parts[i].level + "%" + (parts[i].charging ? " ⚡" : ""))
          return out.join(" · ")
        }
        color: page.theme.dimFg
        font.family: page.theme.uiFontFamily
        font.pixelSize: Style.font.caption
      }

      Text {
        visible: hc.info.error === "missing-tool"
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        text: hc.installHint
        color: page.theme.dimFg
        font.family: page.theme.uiFontFamily
        font.pixelSize: Style.font.caption
      }

      Text {
        visible: hc.info.error !== "" && hc.info.error !== "missing-tool"
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        text: hc.info.error
        color: page.theme.urgent
        font.family: page.theme.uiFontFamily
        font.pixelSize: Style.font.caption
      }

      Flow {
        visible: hc.info.connected && hc.modes.length > 0
        width: parent.width
        spacing: Style.space(5)

        Text {
          textFormat: Text.PlainText
          text: page.root.tr("devices.noise")
          color: page.theme.subtleFg
          font.family: page.theme.uiFontFamily
          font.pixelSize: Style.font.caption - 1
          width: parent.width
        }

        Repeater {
          model: hc.modes
          delegate: PillButton {
            required property string modelData
            theme: page.theme
            text: page.root.noiseModeLabel(modelData)
            active: hc.info.noiseMode === modelData
            onClicked: page.root.setHeadsetCommand(hc.target, "noise", modelData)
          }
        }
      }

      Column {
        visible: hc.target === "sony" && hc.info.connected && (hc.info.ambientLevel !== null || (hc.info.capabilities && hc.info.capabilities.ambient_sound))
        width: parent.width
        spacing: Style.space(2)

        Text {
          textFormat: Text.PlainText
          text: page.root.tr("devices.ambientLevel", Math.round(ambSlider.dragging ? ambSlider.liveValue : (hc.info.ambientLevel !== null ? hc.info.ambientLevel : ambSlider.value)))
          color: page.theme.dimFg
          font.family: page.theme.uiFontFamily
          font.pixelSize: Style.font.caption
        }

        ControlSlider {
          id: ambSlider
          bar: page.root.bar
          width: parent.width
          minimum: 1
          maximum: 20
          step: 1
          integer: true
          value: hc.info.ambientLevel !== null ? hc.info.ambientLevel : 10
          onReleased: function(v) { page.root.setHeadsetCommand(hc.target, "ambient-level", String(Math.round(v))) }
        }
      }

      Flow {
        visible: hc.target === "sony" && hc.info.connected && (hc.info.speakToChat !== null || hc.info.dsee !== null)
        width: parent.width
        spacing: Style.space(5)

        PillButton {
          visible: hc.info.speakToChat !== null
          theme: page.theme
          text: page.root.tr("devices.speakToChat")
          active: hc.info.speakToChat === true
          onClicked: page.root.setHeadsetCommand("sony", "speak-to-chat", hc.info.speakToChat ? "off" : "on")
        }

        PillButton {
          visible: hc.info.dsee !== null
          theme: page.theme
          text: "DSEE"
          active: hc.info.dsee === true
          onClicked: page.root.setHeadsetCommand("sony", "dsee", hc.info.dsee ? "off" : "on")
        }
      }

      Column {
        visible: hc.info.connected && (hc.info.eqPresets || []).length > 0
        width: parent.width
        spacing: Style.space(4)

        Text {
          textFormat: Text.PlainText
          text: page.root.tr("devices.equalizer")
          color: page.theme.subtleFg
          font.family: page.theme.uiFontFamily
          font.pixelSize: Style.font.caption - 1
        }

        Flow {
          width: parent.width
          spacing: Style.space(5)

          Repeater {
            model: hc.info.eqPresets || []
            delegate: PillButton {
              required property string modelData
              theme: page.theme
              text: page.root.eqPresetLabel(modelData)
              active: hc.info.eqPreset === modelData
              onClicked: page.root.setHeadsetCommand(hc.target, "eq", modelData)
            }
          }
        }

        Column {
          visible: (hc.info.eqBands || []).length > 0 || hc.info.clearBass !== null
          width: parent.width
          spacing: Style.space(3)

          Text {
            textFormat: Text.PlainText
            text: page.root.tr("devices.manualEq")
            color: page.theme.subtleFg
            font.family: page.theme.uiFontFamily
            font.pixelSize: Style.font.caption - 1
          }

          RowLayout {
            width: parent.width
            spacing: Style.space(4)

            Repeater {
              model: hc.info.eqBands || []
              delegate: Column {
                required property int index
                required property int modelData
                Layout.fillWidth: true
                spacing: 0

                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  horizontalAlignment: Text.AlignHCenter
                  text: String(modelData > 0 ? "+" + modelData : modelData)
                  color: page.theme.fg
                  font.family: page.theme.fontFamily
                  font.pixelSize: Style.font.caption
                  font.weight: Font.DemiBold
                }

                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  horizontalAlignment: Text.AlignHCenter
                  text: ["400", "1k", "2.5k", "6.3k", "16k"][index] || String(index + 1)
                  color: page.theme.dimFg
                  font.family: page.theme.uiFontFamily
                  font.pixelSize: Style.font.caption - 2
                }
              }
            }
          }

          Text {
            visible: hc.info.clearBass !== null
            width: parent.width
            textFormat: Text.PlainText
            text: page.root.tr("devices.clearBass") + ": " + String(hc.info.clearBass)
            color: page.theme.dimFg
            font.family: page.theme.uiFontFamily
            font.pixelSize: Style.font.caption - 1
          }
        }
      }

      Text {
        visible: !hc.info.connected && hc.info.paired && (hc.info.tool !== null)
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        text: page.root.tr("devices.connectHint")
        color: page.theme.dimFg
        font.family: page.theme.uiFontFamily
        font.pixelSize: Style.font.caption
      }
    }
  }

  Column {
    id: col
    width: parent.width
    spacing: Style.space(10)

    Text {
      visible: page.root.headsetActionMessage !== ""
      width: parent.width
      textFormat: Text.PlainText
      text: page.root.headsetActionMessage
      color: page.root.headsetActionError ? page.theme.urgent : page.theme.accent
      font.family: page.theme.uiFontFamily
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
    }

    // --- Batteries of all devices ---
    BentoCard {
      theme: page.theme
      width: parent.width
      implicitHeight: batteryCol.implicitHeight + Style.space(20)
      padding: Style.space(10)

      Column {
        id: batteryCol
        width: parent.width
        spacing: Style.space(4)

        Text {
          textFormat: Text.PlainText
          text: page.root.tr("devices.batteryTitle")
          color: page.theme.dimFg
          font.family: page.theme.uiFontFamily
          font.pixelSize: Style.font.caption
          font.weight: Font.Bold
          font.letterSpacing: 0.8
        }

        Repeater {
          model: page.root.deviceBatteryRows
          delegate: RowLayout {
            required property var modelData
            width: batteryCol.width
            spacing: Style.space(7)

            Text {
              textFormat: Text.PlainText
              text: modelData.glyph || ""
              color: modelData.connected ? page.theme.fg : page.theme.subtleFg
              font.family: page.theme.fontFamily
              font.pixelSize: Style.font.bodySmall
              Layout.alignment: Qt.AlignVCenter
            }

            Column {
              Layout.fillWidth: true
              spacing: 0

              Text {
                width: parent.width
                textFormat: Text.PlainText
                text: modelData.name
                color: modelData.connected ? page.theme.fg : page.theme.dimFg
                font.family: page.theme.uiFontFamily
                font.pixelSize: Style.font.bodySmall
                font.weight: Font.Medium
                elide: Text.ElideRight
              }

              Text {
                width: parent.width
                textFormat: Text.PlainText
                text: modelData.status
                color: page.theme.subtleFg
                font.family: page.theme.uiFontFamily
                font.pixelSize: Style.font.caption - 1
                elide: Text.ElideRight
              }
            }

            Text {
              visible: modelData.percent >= 0
              textFormat: Text.PlainText
              text: modelData.percent >= 0 ? (modelData.percent + "%") : ""
              color: modelData.percent >= 0 && modelData.percent <= 20 ? page.theme.urgent : page.theme.fg
              font.family: page.theme.fontFamily
              font.pixelSize: Style.font.bodySmall
              font.weight: Font.DemiBold
              Layout.alignment: Qt.AlignVCenter
            }
          }
        }
      }
    }

    HeadsetCard { target: "sony" }
    HeadsetCard { target: "airpods" }
    HeadsetCard { target: "cmf" }

    // --- Elgato Wave 3 mute sync ---
    BentoCard {
      visible: page.root.wave3SyncState.available
      theme: page.theme
      width: parent.width
      implicitHeight: waveCol.implicitHeight + Style.space(20)
      padding: Style.space(10)

      Column {
        id: waveCol
        width: parent.width
        spacing: Style.space(7)

        RowLayout {
          width: parent.width
          spacing: Style.space(8)

          IconBadge {
            theme: page.theme
            size: Style.space(30)
            iconText: page.root.inputMuted ? String.fromCodePoint(0xF036D) : String.fromCodePoint(0xF036C)
            active: !page.root.inputMuted
            urgent: page.root.inputMuted
            interactive: false
          }

          Column {
            Layout.fillWidth: true
            spacing: 1

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: "Elgato Wave 3"
              color: page.theme.fg
              font.family: page.theme.uiFontFamily
              font.pixelSize: Style.font.bodySmall
              font.weight: Font.DemiBold
            }

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: !page.root.wave3SyncState.available
                ? page.root.tr("wave3.notFound")
                : (page.root.wave3SyncState.muted ? page.root.tr("wave3.muted") : page.root.tr("wave3.unmuted"))
              color: page.root.wave3SyncState.available
                ? (page.root.wave3SyncState.muted ? page.theme.urgent : page.theme.accent)
                : page.theme.dimFg
              font.family: page.theme.uiFontFamily
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
            }
          }

          PillButton {
            theme: page.theme
            text: page.root.wave3SyncState.available
              ? (page.root.wave3SyncState.muted ? page.root.tr("wave3.unmute") : page.root.tr("wave3.mute"))
              : page.root.tr("wave3.retry")
            active: page.root.wave3SyncState.available && !page.root.wave3SyncState.muted
            onClicked: {
              if (page.root.wave3SyncState.available) page.root.toggleInputMute()
              else page.root.refreshWave3State()
            }
          }
        }

        Text {
          visible: page.root.wave3SyncState.available && (page.root.wave3SyncState.sources || []).length > 0
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          text: page.root.tr("wave3.sources", (page.root.wave3SyncState.sources || []).join(", "))
          color: page.theme.subtleFg
          font.family: page.theme.fontFamily
          font.pixelSize: Style.font.caption - 1
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          text: page.root.tr("wave3.hint")
          color: page.theme.dimFg
          font.family: page.theme.uiFontFamily
          font.pixelSize: Style.font.caption
        }
      }
    }
  }
}
