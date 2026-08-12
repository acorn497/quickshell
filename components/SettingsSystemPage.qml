import QtQuick
import QtQuick.Controls

Item {
    required property var settings

    // Two manually positioned sections separated by one space5 gap.
    // Keep in sync with the `y` binding on inputProfiles below.
    implicitHeight: hyprlandContent.implicitHeight + inputProfiles.implicitHeight + Tokens.space5

    Column {
        id: hyprlandContent

        width: parent.width
        spacing: Tokens.space3
        visible: settings.selectedSettingsTab === 3

        SectionLabel {
            text: "Hyprland"
            textColor: settings.textColor
            textFamily: settings.textFamily
        }

        SettingsCard {
            width: parent.width
            height: 54
            fillColor: settings.cardColor

            Row {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                spacing: Tokens.space2

                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "monitor"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 74
                    spacing: Tokens.space0

                    Text {
                        text: "No Cursor Warps"
                        color: settings.textColor
                        font.family: settings.titleFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBodyLarge
                    }

                    Text {
                        text: "Set cursor:no_warps at runtime"
                        color: settings.mutedTextColor
                        font.family: settings.textFamily
                        font.weight: Tokens.weightBody
                        font.pixelSize: Tokens.textSmall
                    }
                }

                ToggleSwitch {
                    anchors.verticalCenter: parent.verticalCenter
                    checked: settings.hyprlandCursorNoWarps
                    onColor: settings.activeFillColor
                    offColor: settings.offFillColor
                    knobColor: settings.textColor
                    onToggled: function(checked) {
                        settings.setHyprlandCursorNoWarps(checked);
                    }
                }
            }
        }

        SectionLabel {
            text: "Cursor"
            textColor: settings.textColor
            textFamily: settings.textFamily
            topPadding: Tokens.space5 - Tokens.space3
        }

        SettingsCard {
            width: parent.width
            height: 98
            fillColor: settings.cardColor

            Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                spacing: Tokens.space3

                Row {
                    width: parent.width
                    height: 30
                    spacing: Tokens.space2

                    SvgIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "circle-plus"
                        iconSize: Tokens.iconSmall
                        opacity: 0.74
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - Tokens.iconSmall - Tokens.space2
                        spacing: Tokens.space0

                        Text {
                            text: "Cursor Size"
                            color: settings.textColor
                            font.family: settings.titleFamily
                            font.weight: Tokens.weightEmphasis
                            font.pixelSize: Tokens.textBodyLarge
                        }

                        Text {
                            text: "Bibata Modern Classic · 16–48 px"
                            color: settings.mutedTextColor
                            font.family: settings.textFamily
                            font.weight: Tokens.weightBody
                            font.pixelSize: Tokens.textSmall
                        }
                    }
                }

                Row {
                    width: parent.width
                    height: 24
                    spacing: Tokens.space3

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 24
                        text: "16"
                        color: settings.mutedTextColor
                        font.family: settings.textFamily
                        font.pixelSize: Tokens.textSmall
                    }

                    Rectangle {
                        id: cursorSizeTrack

                        anchors.verticalCenter: parent.verticalCenter
                        // Row leftovers: 24px min label + 42px readout + two gaps.
                        width: parent.width - 24 - 42 - Tokens.space3 * 2
                        height: 3
                        radius: 2
                        color: settings.softBorderColor

                        Rectangle {
                            width: parent.width * (settings.pendingCursorSize - 16) / 32
                            height: parent.height
                            radius: parent.radius
                            color: settings.accentColor
                        }

                        Rectangle {
                            x: Math.max(0, Math.min(parent.width - width, parent.width * (settings.pendingCursorSize - 16) / 32 - width / 2))
                            anchors.verticalCenter: parent.verticalCenter
                            width: 12
                            height: 12
                            radius: height / 2
                            color: settings.textColor
                        }

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -7
                            cursorShape: Qt.PointingHandCursor
                            onPressed: function(mouse) {
                                settings.setCursorSizeFromPosition(mouse.x - 7, cursorSizeTrack.width);
                            }
                            onPositionChanged: function(mouse) {
                                if (pressed)
                                    settings.setCursorSizeFromPosition(mouse.x - 7, cursorSizeTrack.width);
                            }
                            onReleased: settings.commitCursorSize()
                            onCanceled: settings.pendingCursorSize = settings.cursorSize
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 42
                        text: settings.pendingCursorSize + " px"
                        color: settings.textColor
                        font.family: settings.textFamily
                        font.pixelSize: Tokens.textBody
                        horizontalAlignment: Text.AlignRight
                    }
                }
            }
        }
    }

    SettingsInputProfiles {
        id: inputProfiles

        y: hyprlandContent.implicitHeight + Tokens.space5
        width: parent.width
        visible: settings.selectedSettingsTab === 3
        settings: parent.settings
    }
}
