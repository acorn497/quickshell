import QtQuick
import QtQuick.Controls

Item {
    required property var settings

    implicitHeight: appearanceContent.implicitHeight

    Column {
        id: appearanceContent

        width: parent.width
        // space3 between a label and its cards and between sibling cards.
        // Section-to-section distance comes from topPadding on the labels below.
        spacing: Tokens.space3
        visible: settings.selectedSettingsTab === 0

        SectionLabel {
            text: "Mode"
            textColor: settings.textColor
            textFamily: settings.textFamily
        }

        SettingsCard {
            width: parent.width
            height: 54
            fillColor: settings.cardColor

            Row {
                spacing: Tokens.space3

                anchors {
                    fill: parent
                    leftMargin: 18
                    rightMargin: 18
                }

                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "moon"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 140
                    spacing: Tokens.space0

                    Text {
                        text: "UI Style"
                        color: settings.textColor
                        font.family: settings.titleFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBodyLarge
                    }

                    Text {
                        text: "Preview only"
                        color: settings.mutedTextColor
                        font.family: settings.textFamily
                        font.weight: Tokens.weightBody
                        font.pixelSize: Tokens.textSmall
                    }
                }

                Item {
                    width: Math.max(0, parent.width - Tokens.iconSmall - 140 - 52 - 58 - 60 - Tokens.space3 * 5)
                    height: 1
                }

                Repeater {
                    model: settings.uiStyleOptions

                    PillButton {
                        required property var modelData

                        anchors.verticalCenter: parent.verticalCenter
                        width: modelData.width
                        label: modelData.label
                        selected: modelData.selected
                        selectedColor: settings.activeFillColor
                        backgroundColor: settings.mutedCardColor
                        selectedTextColor: settings.textColor
                        mutedTextColor: settings.mutedTextColor
                        textFamily: settings.textFamily
                        textSize: Tokens.textSmall
                        opacity: modelData.selected ? 0.72 : 0.48
                    }
                }
            }
        }

        SettingsCard {
            width: parent.width
            height: 54
            fillColor: settings.cardColor

            Row {
                spacing: Tokens.space3

                anchors {
                    fill: parent
                    leftMargin: 18
                    rightMargin: 18
                }

                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "palette"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 140
                    text: "Theme"
                    color: settings.textColor
                    font.family: settings.titleFamily
                    font.weight: Tokens.weightEmphasis
                    font.pixelSize: Tokens.textBodyLarge
                }

                Item {
                    width: Math.max(0, parent.width - Tokens.iconSmall - 140 - 66 - 72 - Tokens.space3 * 4)
                    height: 1
                }

                Repeater {
                    model: settings.themeOptions

                    PillButton {
                        required property var modelData

                        anchors.verticalCenter: parent.verticalCenter
                        width: modelData.width
                        label: modelData.label
                        selected: settings.selectedTheme === modelData.value
                        interactive: true
                        selectedColor: settings.activeFillColor
                        backgroundColor: settings.mutedCardColor
                        selectedTextColor: settings.textColor
                        mutedTextColor: settings.mutedTextColor
                        textFamily: settings.textFamily
                        textSize: Tokens.textSmall
                        onClicked: settings.themeSelected(modelData.value)
                    }
                }
            }
        }

        SectionLabel {
            text: "Accent"
            textColor: settings.textColor
            textFamily: settings.textFamily
            topPadding: Tokens.space5 - Tokens.space3
        }

        Grid {
            id: accentOptionsGrid

            width: parent.width
            // Two rows of pills; keep in sync with PillButton.implicitHeight.
            height: 28 * 2 + rowSpacing
            columns: 4
            columnSpacing: Tokens.space2
            rowSpacing: Tokens.space2

            Repeater {
                model: settings.accentOptions

                PillButton {
                    required property var modelData

                    width: (accentOptionsGrid.width - accentOptionsGrid.columnSpacing * 3) / 4
                    label: modelData.label
                    selected: settings.dynamicAccentMode === modelData.value
                    interactive: true
                    selectedColor: settings.activeFillColor
                    backgroundColor: settings.mutedCardColor
                    selectedTextColor: settings.textColor
                    mutedTextColor: settings.mutedTextColor
                    textFamily: settings.textFamily
                    textSize: Tokens.textSmall
                    onClicked: settings.dynamicAccentModeSelected(modelData.value)
                }
            }
        }

        SettingsCard {
            width: parent.width
            height: 54
            fillColor: settings.cardColor

            Item {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18

                SvgIcon {
                    id: dynamicAccentIcon

                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    iconName: "sparkles"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Column {
                    id: dynamicAccentText

                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: dynamicAccentIcon.right
                    anchors.leftMargin: Tokens.space2
                    anchors.right: dynamicAccentPalette.left
                    anchors.rightMargin: Tokens.space3
                    spacing: Tokens.space0

                    Text {
                        width: parent.width
                        text: "Dynamic Accent"
                        color: settings.textColor
                        font.family: settings.titleFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBodyLarge
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        text: settings.dynamicAccentEnabled ? settings.dynamicAccentStatus : "Manual"
                        color: settings.mutedTextColor
                        font.family: settings.textFamily
                        font.weight: Tokens.weightBody
                        font.pixelSize: Tokens.textSmall
                        elide: Text.ElideRight
                    }
                }

                Row {
                    id: dynamicAccentPalette

                    anchors.verticalCenter: parent.verticalCenter
                    anchors.right: dynamicAccentResampleButton.left
                    anchors.rightMargin: Tokens.space2
                    spacing: 5

                    Rectangle {
                        width: 16
                        height: 22
                        radius: Tokens.radiusChip
                        color: settings.dynamicAccentEnabled ? settings.dynamicAccentColor : settings.accentColor
                        border.color: settings.softBorderColor
                        border.width: Tokens.borderThin
                    }

                    Rectangle {
                        width: 16
                        height: 22
                        radius: Tokens.radiusChip
                        color: settings.dynamicAccentEnabled ? settings.dynamicAccentAltColor : settings.accentAltColor
                        border.color: settings.softBorderColor
                        border.width: Tokens.borderThin
                    }

                    Rectangle {
                        width: 16
                        height: 22
                        radius: Tokens.radiusChip
                        color: settings.dynamicAccentEnabled ? settings.dynamicAccentSecondaryColor : settings.accentAltColor
                        border.color: settings.softBorderColor
                        border.width: Tokens.borderThin
                    }

                    Rectangle {
                        width: 16
                        height: 22
                        radius: Tokens.radiusChip
                        color: settings.dynamicAccentEnabled ? settings.dynamicAccentTertiaryColor : settings.accentColor
                        border.color: settings.softBorderColor
                        border.width: Tokens.borderThin
                    }

                    Rectangle {
                        width: 16
                        height: 22
                        radius: Tokens.radiusChip
                        color: settings.dynamicAccentEnabled ? settings.dynamicAccentNeutralColor : settings.mutedCardColor
                        border.color: settings.softBorderColor
                        border.width: Tokens.borderThin
                    }
                }

                IconButton {
                    id: dynamicAccentResampleButton

                    anchors.verticalCenter: parent.verticalCenter
                    anchors.right: dynamicAccentToggle.left
                    anchors.rightMargin: Tokens.space2
                    buttonSize: Tokens.tileSmall
                    iconName: "refresh-cw"
                    iconSize: Tokens.iconSmall
                    backgroundColor: settings.mutedCardColor
                    hoverColor: settings.backgroundColorAlt
                    pressedColor: settings.backgroundColorAlt
                    borderColor: settings.softBorderColor
                    hoverBorderWidth: Tokens.borderThin
                    tooltipText: "Resample wallpaper"
                    tooltipDirection: "top"
                    tooltipBackgroundColor: settings.backgroundColor
                    tooltipBorderColor: settings.borderColor
                    tooltipTextColor: settings.textColor
                    tooltipTextFamily: settings.textFamily
                    onClicked: settings.dynamicAccentResampleRequested()
                }

                ToggleSwitch {
                    id: dynamicAccentToggle

                    anchors.verticalCenter: parent.verticalCenter
                    anchors.right: parent.right
                    checked: settings.dynamicAccentEnabled
                    interactive: true
                    onColor: settings.activeFillColor
                    offColor: settings.offFillColor
                    knobColor: settings.textColor
                    onToggled: function(checked) {
                        settings.dynamicAccentSelected(checked);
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
                    iconName: "palette"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 138
                    spacing: Tokens.space0

                    Text {
                        width: parent.width
                        text: "Base Color"
                        color: settings.textColor
                        font.family: settings.titleFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBodyLarge
                    }

                    Text {
                        width: parent.width
                        text: settings.dynamicAccentWallpaperTone === "light" ? "Light wallpaper contrast" : "Dark wallpaper contrast"
                        color: settings.mutedTextColor
                        font.family: settings.textFamily
                        font.weight: Tokens.weightBody
                        font.pixelSize: Tokens.textSmall
                        elide: Text.ElideRight
                    }
                }

                Item {
                    width: Math.max(0, parent.width - Tokens.iconSmall - 138 - basePresetRow.width - baseColorField.width - Tokens.space3 * 4)
                    height: 1
                }

                Row {
                    id: basePresetRow

                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space2

                    Repeater {
                        model: settings.dynamicAccentBaseOptions

                        Rectangle {
                            id: basePreset

                            required property string modelData

                            width: 24
                            height: 24
                            radius: Tokens.radiusChip
                            color: modelData
                            border.width: settings.dynamicAccentBaseColor.toUpperCase() === modelData.toUpperCase() ? Tokens.borderThick : Tokens.borderThin
                            border.color: settings.dynamicAccentBaseColor.toUpperCase() === modelData.toUpperCase() ? settings.textColor : settings.softBorderColor

                            MouseArea {
                                id: basePresetMouse

                                anchors.fill: parent
                                anchors.margins: -3
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    baseColorInput.text = basePreset.modelData;
                                    settings.dynamicAccentBaseColorSelected(basePreset.modelData);
                                }
                            }

                            MinimalTooltip {
                                parent: basePreset
                                visible: basePresetMouse.containsMouse
                                text: modelData.toUpperCase()
                                direction: "top"
                                backgroundColor: settings.backgroundColor
                                borderColor: settings.borderColor
                                textColor: settings.textColor
                                textFamily: settings.textFamily
                            }
                        }
                    }
                }

                Rectangle {
                    id: baseColorField

                    anchors.verticalCenter: parent.verticalCenter
                    width: 92
                    height: Tokens.controlMedium
                    radius: Tokens.radiusTile
                    color: settings.mutedCardColor
                    border.width: baseColorInput.activeFocus ? Tokens.borderThin : 0
                    border.color: settings.accentColor

                    TextInput {
                        id: baseColorInput

                        function commit() {
                            const value = text.trim().toUpperCase();
                            if (value.match(/^#[0-9A-F]{6}$/)) {
                                text = value;
                                settings.dynamicAccentBaseColorSelected(value);
                            } else {
                                text = settings.dynamicAccentBaseColor.toUpperCase();
                            }
                        }

                        anchors.fill: parent
                        anchors.leftMargin: Tokens.padRow
                        anchors.rightMargin: Tokens.padRow
                        text: settings.dynamicAccentBaseColor.toUpperCase()
                        color: settings.textColor
                        selectionColor: settings.activeFillColor
                        selectedTextColor: settings.textColor
                        font.family: settings.monoFamily
                        font.pixelSize: Tokens.textBody
                        verticalAlignment: TextInput.AlignVCenter
                        maximumLength: 7
                        selectByMouse: true
                        onActiveFocusChanged: {
                            settings.englishInputFocusChanged(activeFocus);
                        }
                        onAccepted: commit()
                        onEditingFinished: commit()
                    }
                }
            }
        }

        SectionLabel {
            text: "Wallpaper"
            textColor: settings.textColor
            textFamily: settings.textFamily
            topPadding: Tokens.space5 - Tokens.space3
        }

        SettingsCard {
            width: parent.width
            height: 136
            fillColor: settings.cardColor

            Item {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18

                Column {
                    id: wallpaperTransitionContent

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space3

                    Item {
                        width: parent.width
                        height: wallpaperTransitionText.implicitHeight

                        SvgIcon {
                            id: wallpaperTransitionIcon

                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            iconName: "image"
                            iconSize: Tokens.iconSmall
                            opacity: 0.74
                        }

                        Column {
                            id: wallpaperTransitionText

                            anchors.left: wallpaperTransitionIcon.right
                            anchors.leftMargin: Tokens.space2
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Tokens.space0

                            Text {
                                width: parent.width
                                text: "Transition"
                                color: settings.textColor
                                font.family: settings.titleFamily
                                font.weight: Tokens.weightEmphasis
                                font.pixelSize: Tokens.textBodyLarge
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: "awww wallpaper effect"
                                color: settings.mutedTextColor
                                font.family: settings.textFamily
                                font.weight: Tokens.weightBody
                                font.pixelSize: Tokens.textSmall
                                elide: Text.ElideRight
                            }
                        }
                    }

                    Flow {
                        id: wallpaperTransitionFlow

                        width: parent.width
                        spacing: Tokens.space2

                        Repeater {
                            model: settings.wallpaperTransitionOptions

                            PillButton {
                                required property var modelData

                                width: modelData.width
                                label: modelData.label
                                selected: settings.wallpaperTransitionType === modelData.value
                                interactive: true
                                selectedColor: settings.activeFillColor
                                backgroundColor: settings.mutedCardColor
                                selectedTextColor: settings.textColor
                                mutedTextColor: settings.mutedTextColor
                                textFamily: settings.textFamily
                                textSize: Tokens.textSmall
                                onClicked: settings.wallpaperTransitionTypeSelected(modelData.value)
                            }
                        }
                    }
                }
            }
        }

        SettingsCard {
            width: parent.width
            height: 54
            fillColor: settings.cardColor

            Row {
                spacing: Tokens.space3

                anchors {
                    fill: parent
                    leftMargin: 18
                    rightMargin: 18
                }

                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "gauge"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 138
                    text: "Duration"
                    color: settings.textColor
                    font.family: settings.titleFamily
                    font.weight: Tokens.weightEmphasis
                    font.pixelSize: Tokens.textBodyLarge
                }

                Item {
                    width: Math.max(0, parent.width - Tokens.iconSmall - 138 - 56 * 5 - Tokens.space3 * 7)
                    height: 1
                }

                Repeater {
                    model: settings.wallpaperTransitionDurationOptions

                    PillButton {
                        required property var modelData

                        anchors.verticalCenter: parent.verticalCenter
                        width: modelData.width
                        label: modelData.label
                        selected: Math.abs(settings.wallpaperTransitionDuration - modelData.value) < 0.05
                        interactive: true
                        selectedColor: settings.activeFillColor
                        backgroundColor: settings.mutedCardColor
                        selectedTextColor: settings.textColor
                        mutedTextColor: settings.mutedTextColor
                        textFamily: settings.textFamily
                        textSize: Tokens.textSmall
                        onClicked: settings.wallpaperTransitionDurationSelected(modelData.value)
                    }
                }
            }
        }

        SettingsCard {
            width: parent.width
            height: 54
            fillColor: settings.cardColor

            Row {
                spacing: Tokens.space3

                anchors {
                    fill: parent
                    leftMargin: 18
                    rightMargin: 18
                }

                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "activity"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 138
                    text: "FPS"
                    color: settings.textColor
                    font.family: settings.titleFamily
                    font.weight: Tokens.weightEmphasis
                    font.pixelSize: Tokens.textBodyLarge
                }

                Item {
                    width: Math.max(0, parent.width - Tokens.iconSmall - 138 - 48 * 3 - 56 - Tokens.space3 * 6)
                    height: 1
                }

                Repeater {
                    model: settings.wallpaperTransitionFpsOptions

                    PillButton {
                        required property var modelData

                        anchors.verticalCenter: parent.verticalCenter
                        width: modelData.width
                        label: modelData.label
                        selected: settings.wallpaperTransitionFps === modelData.value
                        interactive: true
                        selectedColor: settings.activeFillColor
                        backgroundColor: settings.mutedCardColor
                        selectedTextColor: settings.textColor
                        mutedTextColor: settings.mutedTextColor
                        textFamily: settings.textFamily
                        textSize: Tokens.textSmall
                        onClicked: settings.wallpaperTransitionFpsSelected(modelData.value)
                    }
                }
            }
        }

        SectionLabel {
            text: "Blur"
            textColor: settings.textColor
            textFamily: settings.textFamily
            topPadding: Tokens.space5 - Tokens.space3
        }

        SettingsCard {
            width: parent.width
            height: 54
            fillColor: settings.cardColor

            Row {
                spacing: Tokens.space2

                anchors {
                    fill: parent
                    leftMargin: 18
                    rightMargin: 18
                }

                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "wind"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 74
                    spacing: Tokens.space0

                    Text {
                        text: "Background Blur"
                        color: settings.textColor
                        font.family: settings.titleFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBodyLarge
                    }

                    Text {
                        text: "Strongest " + settings.pendingBlurStrength + "%"
                        color: settings.mutedTextColor
                        font.family: settings.textFamily
                        font.weight: Tokens.weightBody
                        font.pixelSize: Tokens.textSmall
                    }
                }

                ToggleSwitch {
                    anchors.verticalCenter: parent.verticalCenter
                    checked: settings.blurStrength > 0
                    onColor: settings.activeFillColor
                    offColor: settings.offFillColor
                    knobColor: settings.textColor
                    onToggled: function(checked) {
                        settings.setBlurEnabled(checked);
                    }
                }
            }
        }

        SettingsCard {
            width: parent.width
            height: 54
            fillColor: settings.cardColor

            Row {
                spacing: Tokens.space3

                anchors {
                    fill: parent
                    leftMargin: 18
                    rightMargin: 18
                }

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space2
                    width: 92

                    SvgIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "circle-plus"
                        iconSize: Tokens.iconSmall
                        opacity: 0.74
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Strength"
                        color: settings.textColor
                        font.family: settings.titleFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBodyLarge
                    }
                }

                Rectangle {
                    id: blurTrack

                    anchors.verticalCenter: parent.verticalCenter
                    // Fills what the 92px label group, the 30px readout and the
                    // two row gaps leave behind.
                    width: parent.width - 92 - 30 - Tokens.space3 * 2
                    height: 3
                    radius: 2
                    color: settings.softBorderColor

                    Rectangle {
                        width: parent.width * (settings ? settings.pendingBlurStrength : 0) / 100
                        height: parent.height
                        radius: parent.radius
                        color: settings.accentColor
                    }

                    Rectangle {
                        x: Math.max(0, Math.min(parent.width - width, parent.width * (settings ? settings.pendingBlurStrength : 0) / 100 - width / 2))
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
                            settings.setBlurFromPosition(mouse.x - 7, blurTrack.width);
                        }
                        onPositionChanged: function(mouse) {
                            if (pressed)
                                settings.setBlurFromPosition(mouse.x - 7, blurTrack.width);
                        }
                        onReleased: settings.commitBlurStrength()
                        onCanceled: settings.commitBlurStrength()
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30
                    text: settings.pendingBlurStrength + "%"
                    color: settings.textColor
                    font.family: settings.textFamily
                    font.pixelSize: Tokens.textBody
                    horizontalAlignment: Text.AlignRight
                }
            }
        }
    }
}
