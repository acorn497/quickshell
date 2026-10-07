import QtQuick
import QtQuick.Controls

Item {
    required property var settings

    // Two manually positioned sections separated by one space5 gap. Keep in
    // sync with the `y` binding on launcherContent below. Motion moved to
    // SettingsCompositorPage.qml.
    implicitHeight: workspaceContent.implicitHeight + launcherContent.implicitHeight + Tokens.space5

    Column {
        id: workspaceContent

        width: parent.width
        spacing: Tokens.space3
        visible: settings.selectedSettingsTab === 1

        SectionLabel {
            text: "Workspace Overview"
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
                    iconName: "panel-bottom"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 74
                    spacing: Tokens.space0

                    Text {
                        text: "Window Drag"
                        color: settings.textColor
                        font.family: settings.titleFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBodyLarge
                    }

                    Text {
                        text: "Allow carrying windows between workspaces"
                        color: settings.mutedTextColor
                        font.family: settings.textFamily
                        font.weight: Tokens.weightBody
                        font.pixelSize: Tokens.textSmall
                    }
                }

                ToggleSwitch {
                    anchors.verticalCenter: parent.verticalCenter
                    checked: settings.workspaceWindowDragEnabled
                    onColor: settings.activeFillColor
                    offColor: settings.offFillColor
                    knobColor: settings.textColor
                    onToggled: function(checked) {
                        settings.workspaceWindowDragSelected(checked);
                    }
                }
            }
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
                    iconName: "link"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 74
                    spacing: Tokens.space0

                    Text {
                        text: "Swap Tiling Windows"
                        color: settings.textColor
                        font.family: settings.titleFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBodyLarge
                    }

                    Text {
                        text: "Use drop target for tiled windows"
                        color: settings.mutedTextColor
                        font.family: settings.textFamily
                        font.weight: Tokens.weightBody
                        font.pixelSize: Tokens.textSmall
                    }
                }

                ToggleSwitch {
                    anchors.verticalCenter: parent.verticalCenter
                    checked: settings.workspaceTileSwapEnabled
                    onColor: settings.activeFillColor
                    offColor: settings.offFillColor
                    knobColor: settings.textColor
                    onToggled: function(checked) {
                        settings.workspaceTileSwapSelected(checked);
                    }
                }
            }
        }

        SettingsCard {
            width: parent.width
            height: 54
            fillColor: settings.cardColor

            Row {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                spacing: Tokens.space3

                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "link"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 154
                    text: "Swap Target"
                    color: settings.textColor
                    font.family: settings.titleFamily
                    font.weight: Tokens.weightEmphasis
                    font.pixelSize: Tokens.textBodyLarge
                }

                Item {
                    width: Math.max(0, parent.width - Tokens.iconSmall - 154 - 76 - 72 - Tokens.space3 * 4)
                    height: 1
                }

                Repeater {
                    model: settings.swapTargetOptions

                    PillButton {
                        required property var modelData

                        anchors.verticalCenter: parent.verticalCenter
                        width: modelData.width
                        label: modelData.label
                        selected: settings.tileSwapTargetMode === modelData.value
                        interactive: true
                        selectedColor: settings.activeFillColor
                        backgroundColor: settings.mutedCardColor
                        selectedTextColor: settings.textColor
                        mutedTextColor: settings.mutedTextColor
                        textFamily: settings.textFamily
                        textSize: Tokens.textSmall
                        onClicked: settings.tileSwapTargetModeSelected(modelData.value)
                    }
                }
            }
        }
    }

    Column {
        id: launcherContent

        y: settings.selectedSettingsTab === 1 ? workspaceContent.implicitHeight + Tokens.space5 : 0
        width: parent.width
        spacing: Tokens.space3
        visible: settings.selectedSettingsTab === 1

        SectionLabel {
            text: "Launcher"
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
                spacing: Tokens.space3

                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "search"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 154
                    text: "Default Tab"
                    color: settings.textColor
                    font.family: settings.titleFamily
                    font.weight: Tokens.weightEmphasis
                    font.pixelSize: Tokens.textBodyLarge
                }

                Item {
                    width: Math.max(0, parent.width - Tokens.iconSmall - 154 - 62 - 64 - Tokens.space3 * 4)
                    height: 1
                }

                PillButton {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 62
                    label: "Apps"
                    selected: settings.launcherDefaultTab === 0
                    interactive: true
                    selectedColor: settings.activeFillColor
                    backgroundColor: settings.mutedCardColor
                    selectedTextColor: settings.textColor
                    mutedTextColor: settings.mutedTextColor
                    textFamily: settings.textFamily
                    textSize: Tokens.textSmall
                    onClicked: settings.launcherDefaultTabSelected(0)
                }

                PillButton {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 64
                    label: "Files"
                    selected: settings.launcherDefaultTab === 1
                    interactive: true
                    selectedColor: settings.activeFillColor
                    backgroundColor: settings.mutedCardColor
                    selectedTextColor: settings.textColor
                    mutedTextColor: settings.mutedTextColor
                    textFamily: settings.textFamily
                    textSize: Tokens.textSmall
                    onClicked: settings.launcherDefaultTabSelected(1)
                }
            }
        }
    }
}
