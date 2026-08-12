import QtQuick
import Quickshell.Services.Pipewire
import ".."

Column {
    id: volumePage

    property var panel

    spacing: Tokens.space3

    SidePanelBackButton {
        id: volumeBackButton

        width: Tokens.backButtonWidth
        panel: volumePage.panel
        onClicked: panel.closeLaunchPage()
    }

    SidePanelPageHeader {
        id: volumeHeader

        width: parent.width
        panel: volumePage.panel
        iconName: "volume-2"
        showIcon: false
        title: "Volume Mixer"
        subtitle: Pipewire.ready ? "Devices and active streams" : "Audio service unavailable"
    }

    SidePanelCard {
        id: volumeDeviceCard

        width: parent.width
        // Two standard rows plus their gap and the card padding on every side.
        height: Tokens.rowHeight * 2 + Tokens.space2 + Tokens.padCard * 2
        panel: volumePage.panel
        clip: true

        Column {
            anchors.fill: parent
            anchors.margins: Tokens.padCard
            spacing: Tokens.space2

            SidePanelVolumeRow {
                width: parent.width
                panel: volumePage.panel
                node: Pipewire.defaultAudioSink
                iconName: "volume-2"
                title: "Output"
            }

            SidePanelVolumeRow {
                width: parent.width
                panel: volumePage.panel
                node: Pipewire.defaultAudioSource
                iconName: "mic"
                title: "Input"
            }
        }
    }

    SidePanelCard {
        id: volumeStreamsCard

        width: parent.width
        height: Math.max(0, parent.height - volumeBackButton.height - volumeHeader.height - volumeDeviceCard.height - volumePage.spacing * 3)
        panel: volumePage.panel
        clip: true

        Column {
            anchors.fill: parent
            anchors.margins: Tokens.padCard
            spacing: Tokens.space3

            Text {
                id: streamsTitle

                width: parent.width
                text: "Application Streams"
                color: panel.textColor
                font.family: panel.textFamily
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

                        SidePanelVolumeRow {
                            width: streamList.width
                            panel: volumePage.panel
                            node: modelData
                            iconName: "volume-2"
                            title: panel.nodeTitle(modelData)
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
