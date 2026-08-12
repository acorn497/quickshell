import QtQuick
import QtQuick.Controls

Item {
    required property var settings

    // Three manually positioned sections separated by space5 each, so the sum
    // carries two gaps. Keep this in sync with the `y` bindings below.
    implicitHeight: workspaceContent.implicitHeight + launcherContent.implicitHeight + motionContent.implicitHeight + Tokens.space5 * 2

    Column {
        id: workspaceContent

        width: parent.width
        spacing: Tokens.space3
        visible: settings.selectedSettingsTab === 1

        SectionLabel {
            text: "Workspace Preview"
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
                    iconName: "layout-grid"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 132
                    text: "Preview Size"
                    color: settings.textColor
                    font.family: settings.titleFamily
                    font.weight: Tokens.weightEmphasis
                    font.pixelSize: Tokens.textBodyLarge
                }

                Rectangle {
                    id: workspaceScaleTrack

                    anchors.verticalCenter: parent.verticalCenter
                    // Row leftovers: icon + 132 label + 40 readout + three gaps.
                    width: parent.width - Tokens.iconSmall - 132 - 40 - Tokens.space3 * 3
                    height: 3
                    radius: 2
                    color: settings.softBorderColor

                    Rectangle {
                        width: parent.width * (settings.workspacePreviewScale - 85) / 35
                        height: parent.height
                        radius: parent.radius
                        color: settings.accentColor
                    }

                    Rectangle {
                        x: Math.max(0, Math.min(parent.width - width, parent.width * (settings.workspacePreviewScale - 85) / 35 - width / 2))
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
                            settings.setWorkspaceScaleFromPosition(mouse.x - 7, workspaceScaleTrack.width);
                        }
                        onPositionChanged: function(mouse) {
                            if (pressed)
                                settings.setWorkspaceScaleFromPosition(mouse.x - 7, workspaceScaleTrack.width);
                        }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 40
                    text: settings.workspacePreviewScale + "%"
                    color: settings.textColor
                    font.family: settings.textFamily
                    font.pixelSize: Tokens.textBody
                    horizontalAlignment: Text.AlignRight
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
                    iconName: "monitor"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 132
                    text: "Canvas Opacity"
                    color: settings.textColor
                    font.family: settings.titleFamily
                    font.weight: Tokens.weightEmphasis
                    font.pixelSize: Tokens.textBodyLarge
                }

                Rectangle {
                    id: workspaceOpacityTrack

                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - Tokens.iconSmall - 132 - 40 - Tokens.space3 * 3
                    height: 3
                    radius: 2
                    color: settings.softBorderColor

                    Rectangle {
                        width: parent.width * (settings.workspaceCanvasOpacity - 10) / 35
                        height: parent.height
                        radius: parent.radius
                        color: settings.accentColor
                    }

                    Rectangle {
                        x: Math.max(0, Math.min(parent.width - width, parent.width * (settings.workspaceCanvasOpacity - 10) / 35 - width / 2))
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
                            settings.setWorkspaceOpacityFromPosition(mouse.x - 7, workspaceOpacityTrack.width);
                        }
                        onPositionChanged: function(mouse) {
                            if (pressed)
                                settings.setWorkspaceOpacityFromPosition(mouse.x - 7, workspaceOpacityTrack.width);
                        }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 40
                    text: settings.workspaceCanvasOpacity + "%"
                    color: settings.textColor
                    font.family: settings.textFamily
                    font.pixelSize: Tokens.textBody
                    horizontalAlignment: Text.AlignRight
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
                    iconName: "panel-bottom"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 132
                    text: "Tab Icon Size"
                    color: settings.textColor
                    font.family: settings.titleFamily
                    font.weight: Tokens.weightEmphasis
                    font.pixelSize: Tokens.textBodyLarge
                }

                Rectangle {
                    id: workspaceIconTrack

                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - Tokens.iconSmall - 132 - 40 - Tokens.space3 * 3
                    height: 3
                    radius: 2
                    color: settings.softBorderColor

                    Rectangle {
                        width: parent.width * (settings.workspaceIconSize - 24) / 20
                        height: parent.height
                        radius: parent.radius
                        color: settings.accentColor
                    }

                    Rectangle {
                        x: Math.max(0, Math.min(parent.width - width, parent.width * (settings.workspaceIconSize - 24) / 20 - width / 2))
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
                            settings.setWorkspaceIconSizeFromPosition(mouse.x - 7, workspaceIconTrack.width);
                        }
                        onPositionChanged: function(mouse) {
                            if (pressed)
                                settings.setWorkspaceIconSizeFromPosition(mouse.x - 7, workspaceIconTrack.width);
                        }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 40
                    text: settings.workspaceIconSize + "px"
                    color: settings.textColor
                    font.family: settings.textFamily
                    font.pixelSize: Tokens.textBody
                    horizontalAlignment: Text.AlignRight
                }
            }
        }

        SectionLabel {
            text: "Drag"
            textColor: settings.textColor
            textFamily: settings.textFamily
            topPadding: Tokens.space5 - Tokens.space3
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
                    iconName: "layout-grid"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 74
                    spacing: Tokens.space0

                    Text {
                        text: "Close After Workspace Switch"
                        color: settings.textColor
                        font.family: settings.titleFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBodyLarge
                    }

                    Text {
                        text: "Dismiss manager when clicking a workspace"
                        color: settings.mutedTextColor
                        font.family: settings.textFamily
                        font.weight: Tokens.weightBody
                        font.pixelSize: Tokens.textSmall
                    }
                }

                ToggleSwitch {
                    anchors.verticalCenter: parent.verticalCenter
                    checked: settings.closeWorkspaceManagerOnSwitch
                    onColor: settings.activeFillColor
                    offColor: settings.offFillColor
                    knobColor: settings.textColor
                    onToggled: function(checked) {
                        settings.closeWorkspaceManagerOnSwitchSelected(checked);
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
                    iconName: "panel-bottom"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 74
                    spacing: Tokens.space0

                    Text {
                        text: "Window Tab Drag"
                        color: settings.textColor
                        font.family: settings.titleFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBodyLarge
                    }

                    Text {
                        text: "Allow dragging previews between workspaces"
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

    Column {
        id: motionContent

        y: settings.selectedSettingsTab === 1 ? workspaceContent.implicitHeight + launcherContent.implicitHeight + Tokens.space5 * 2 : 0
        width: parent.width
        spacing: Tokens.space3
        visible: settings.selectedSettingsTab === 1

        SectionLabel {
            text: "Motion"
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
                    iconName: "wind"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 154
                    text: "Animation Speed"
                    color: settings.textColor
                    font.family: settings.titleFamily
                    font.weight: Tokens.weightEmphasis
                    font.pixelSize: Tokens.textBodyLarge
                }

                Item {
                    width: Math.max(0, parent.width - Tokens.iconSmall - 154 - 58 - 82 - 54 - Tokens.space3 * 5)
                    height: 1
                }

                Repeater {
                    model: settings.motionOptions

                    PillButton {
                        required property var modelData

                        anchors.verticalCenter: parent.verticalCenter
                        width: modelData.width
                        label: modelData.label
                        selected: settings.motionLevel === modelData.value
                        interactive: true
                        selectedColor: settings.activeFillColor
                        backgroundColor: settings.mutedCardColor
                        selectedTextColor: settings.textColor
                        mutedTextColor: settings.mutedTextColor
                        textFamily: settings.textFamily
                        textSize: Tokens.textSmall
                        onClicked: settings.motionLevelSelected(modelData.value)
                    }
                }
            }
        }
    }
}
