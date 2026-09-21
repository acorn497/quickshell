import QtQuick
import Quickshell.Services.Pipewire
import ".."

Column {
    id: volumePage

    property var host

    spacing: Tokens.space3

    ControlCenterPageHeader {
        id: volumeHeader

        width: parent.width
        host: volumePage.host
        iconName: "volume-2"
        showIcon: false
        title: "Volume Mixer"
        subtitle: Pipewire.ready ? "Devices and active streams" : "Audio service unavailable"
    }

    ControlCenterCard {
        id: volumeDeviceCard

        width: parent.width
        // Two standard rows plus their gap and the card padding on every side.
        height: Tokens.rowHeight * 2 + Tokens.space2 + Tokens.padCard * 2
        host: volumePage.host
        clip: true

        Column {
            anchors.fill: parent
            anchors.margins: Tokens.padCard
            spacing: Tokens.space2

            ControlCenterVolumeRow {
                width: parent.width
                host: volumePage.host
                node: Pipewire.defaultAudioSink
                iconName: "volume-2"
                title: "Output"
            }

            ControlCenterVolumeRow {
                width: parent.width
                host: volumePage.host
                node: Pipewire.defaultAudioSource
                iconName: "mic"
                title: "Input"
            }
        }
    }

    ControlCenterCard {
        id: volumeStreamsCard

        width: parent.width
        height: Math.max(0, parent.height - volumeHeader.height - volumeDeviceCard.height - volumePage.spacing * 2)
        host: volumePage.host
        clip: true

        Column {
            anchors.fill: parent
            anchors.margins: Tokens.padCard
            spacing: Tokens.space3

            Text {
                id: streamsTitle

                width: parent.width
                text: "Application Streams"
                color: host.textColor
                font.family: host.textFamily
                font.pixelSize: Tokens.textBodyLarge
                font.weight: Tokens.weightTitle
                elide: Text.ElideRight
            }

            Flickable {
                width: parent.width
                height: Math.max(0, parent.height - streamsTitle.implicitHeight - parent.spacing)
                clip: true
                contentHeight: streamList.height
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: streamList

                    width: parent.width
                    spacing: Tokens.space2

                    Repeater {
                        model: Pipewire.nodes

                        ControlCenterVolumeRow {
                            width: streamList.width
                            host: volumePage.host
                            node: modelData
                            iconName: "volume-2"
                            title: host.nodeTitle(modelData)
                            streamMode: true
                            visible: modelData && modelData.isStream && modelData.audio
                            height: visible ? Tokens.rowHeight : 0
                        }
                    }
                }
            }
        }
    }
}
