import QtQuick
import ".."

Rectangle {
    id: volumeRow

    property var panel
    property var node
    property string iconName: "volume-2"
    property string title: ""
    property bool streamMode: false
    readonly property bool hasNode: node && node.audio
    readonly property bool muted: hasNode && node.audio.muted
    readonly property real volumeLevel: hasNode ? panel.clamp01(node.audio.volume) : 0

    height: Tokens.rowHeight
    radius: Tokens.radiusRow
    color: panel.panelCardColor
    border.color: panel.softBorderColor
    border.width: Tokens.borderThin
    opacity: hasNode ? 1 : 0.48

    Row {
        anchors.fill: parent
        anchors.margins: Tokens.padRow
        spacing: Tokens.space2

        Rectangle {
            id: muteButton

            width: Tokens.tileSmall
            height: Tokens.tileSmall
            anchors.verticalCenter: parent.verticalCenter
            radius: Tokens.radiusTile
            color: volumeRow.muted ? panel.panelOffFillColor : panel.panelActiveFillColor

            SvgIcon {
                anchors.centerIn: parent
                iconName: volumeRow.muted ? "volume-x" : volumeRow.iconName
                iconSize: Tokens.iconMedium
                opacity: 0.88
            }

            MinimalTooltip {
                parent: muteButton
                visible: muteMouse.containsMouse
                text: volumeRow.muted ? "Unmute" : "Mute"
                direction: "right"
                backgroundColor: panel.panelBackgroundColor
                borderColor: panel.borderColor
                textColor: panel.textColor
                textFamily: panel.textFamily
            }

            MouseArea {
                id: muteMouse

                anchors.fill: parent
                enabled: volumeRow.hasNode
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: panel.toggleNodeMute(volumeRow.node)
            }
        }

        Column {
            width: parent.width - Tokens.tileSmall - volumeState.width - Tokens.space2 * 2
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.space1

            Row {
                width: parent.width
                height: 18
                spacing: Tokens.space2

                Text {
                    width: parent.width - volumeLevelText.width - parent.spacing
                    anchors.verticalCenter: parent.verticalCenter
                    text: volumeRow.title.length > 0 ? volumeRow.title : panel.nodeTitle(volumeRow.node)
                    color: panel.textColor
                    font.family: panel.textFamily
                    font.pixelSize: Tokens.textBody
                    font.weight: Tokens.weightEmphasis
                    elide: Text.ElideRight
                }

                Text {
                    id: volumeLevelText

                    width: 36
                    anchors.verticalCenter: parent.verticalCenter
                    text: Math.round(volumeRow.volumeLevel * 100) + "%"
                    color: panel.mutedTextColor
                    font.family: panel.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightBody
                    horizontalAlignment: Text.AlignRight
                }
            }

            Rectangle {
                width: parent.width
                height: 7
                radius: 4
                color: panel.softBorderColor

                Rectangle {
                    width: Math.max(0, parent.width * volumeRow.volumeLevel)
                    height: parent.height
                    radius: parent.radius
                    color: volumeRow.muted ? panel.mutedTextColor : panel.accentColor
                    opacity: volumeRow.muted ? 0.45 : 0.9
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: volumeRow.hasNode
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: function(mouse) {
                        panel.setNodeVolume(volumeRow.node, mouse.x / width);
                    }
                    onPositionChanged: function(mouse) {
                        if (pressed)
                            panel.setNodeVolume(volumeRow.node, mouse.x / width);
                    }
                }
            }
        }

        Text {
            id: volumeState

            width: 34
            anchors.verticalCenter: parent.verticalCenter
            text: volumeRow.hasNode ? (volumeRow.muted ? "Muted" : "") : "N/A"
            color: panel.mutedTextColor
            font.family: panel.textFamily
            font.pixelSize: Tokens.textCaption
            font.weight: Tokens.weightBody
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
        }
    }
}
