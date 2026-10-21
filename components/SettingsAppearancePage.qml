import QtQuick
import QtQuick.Layouts

Item {
    id: appearancePage
    required property var settings
    implicitHeight: content.implicitHeight

    Column {
        id: content
        width: parent.width
        spacing: Tokens.space3

        SectionLabel {
            text: "Theme"
            textColor: settings.textColor
            textFamily: settings.textFamily
        }

        SettingsRow {
            settings: appearancePage.settings
            iconName: "moon"
            title: "UI Style"
            subtitle: settings.uiStyle === "classic" ? "Opaque panels" : "Translucent with blur"
            resetKeys: ["uiStyle"]
            contentSpacing: Tokens.space3

            SettingsSegmented {
                settings: appearancePage.settings
                options: settings.uiStyleOptions
                current: settings.uiStyle
                onSelected: function(value) {
                    settings.uiStyleSelected(value);
                }
            }
        }

        SettingsRow {
            settings: appearancePage.settings
            iconName: "sun-dim"
            title: "Mode"
            resetKeys: ["colorScheme"]
            contentSpacing: Tokens.space3

            SettingsSegmented {
                settings: appearancePage.settings
                options: settings.colorSchemeOptions
                current: settings.colorScheme
                onSelected: function(value) {
                    settings.colorSchemeSelected(value);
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
            height: accentOptionsRepeater.itemAt(0) ? accentOptionsRepeater.itemAt(0).implicitHeight * 2 + rowSpacing : 0
            columns: 4
            columnSpacing: Tokens.space2
            rowSpacing: Tokens.space2

            Repeater {
                id: accentOptionsRepeater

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

        SettingsRow {
            settings: appearancePage.settings
            iconName: "sparkles"
            title: "Dynamic Accent"
            subtitle: settings.dynamicAccentEnabled ? settings.dynamicAccentStatus : "Manual"
            resetKeys: ["dynamicAccentEnabled", "dynamicAccentMode"]
            labelWidth: 0
            contentSpacing: Tokens.space2

            Row {
                spacing: 5
                Layout.alignment: Qt.AlignVCenter
                Layout.leftMargin: Tokens.space1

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
                Layout.preferredWidth: Tokens.tileSmall
                onClicked: settings.dynamicAccentResampleRequested()
            }

            ToggleSwitch {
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

        SettingsCard {
            width: parent.width
            height: Tokens.settingsRowHeight
            fillColor: settings.cardColor

            Row {
                anchors.fill: parent
                anchors.leftMargin: Tokens.settingsRowInset
                anchors.rightMargin: Tokens.settingsRowInset
                spacing: Tokens.space3

                Row {
                    height: parent.height
                    spacing: Tokens.settingsIconGap

                    SvgIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "palette"
                        iconSize: Tokens.iconSmall
                        opacity: 0.74
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Tokens.settingsLabelWidth - Tokens.space0
                        spacing: Tokens.space0

                        Row {
                            width: parent.width
                            spacing: Tokens.space1
                            Text {
                                width: Math.min(implicitWidth, parent.width - baseColorReset.width - parent.spacing)
                                text: "Base Color"
                                color: settings.textColor
                                font.family: settings.titleFamily
                                font.weight: Tokens.weightEmphasis
                                font.pixelSize: Tokens.textBodyLarge
                                elide: Text.ElideRight
                            }
                            SettingsResetButton { id: baseColorReset; settings: appearancePage.settings; keys: ["dynamicAccentBaseColor"] }
                        }

                        Text {
                            width: parent.width
                            text: settings.dynamicAccentBaseColor === "auto" ? "Auto · from wallpaper" : settings.dynamicAccentWallpaperTone === "light" ? "Light wallpaper contrast" : "Dark wallpaper contrast"
                            color: settings.mutedTextColor
                            font.family: settings.textFamily
                            font.weight: Tokens.weightBody
                            font.pixelSize: Tokens.textSmall
                            elide: Text.ElideRight
                        }
                    }
                }

                Item {
                    width: Math.max(0, parent.width - Tokens.iconSmall - Tokens.settingsIconGap - (Tokens.settingsLabelWidth - Tokens.space0) - basePresetRow.width - baseColorField.width - Tokens.space3 * 3)
                    height: 1
                }

                Row {
                    id: basePresetRow

                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space2

                    Rectangle {
                        id: baseAutoPreset

                        width: baseAutoLabel.implicitWidth + Tokens.space3 * 2
                        height: 24
                        radius: Tokens.radiusChip
                        color: settings.mutedCardColor
                        border.width: settings.dynamicAccentBaseColor === "auto" ? Tokens.borderThick : Tokens.borderThin
                        border.color: settings.dynamicAccentBaseColor === "auto" ? settings.textColor : settings.softBorderColor

                        Text {
                            id: baseAutoLabel
                            anchors.centerIn: parent
                            text: "Auto"
                            color: settings.textColor
                            font.family: settings.textFamily
                            font.pixelSize: Tokens.textSmall
                        }

                        MouseArea {
                            id: baseAutoMouse
                            anchors.fill: parent
                            anchors.margins: -3
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                settings.dynamicAccentBaseColorSelected("auto");
                                baseColorInput.showCurrent();
                            }
                        }

                        MinimalTooltip {
                            parent: baseAutoPreset
                            visible: baseAutoMouse.containsMouse
                            text: "Derive from wallpaper"
                            direction: "top"
                            backgroundColor: settings.backgroundColor
                            borderColor: settings.borderColor
                            textColor: settings.textColor
                            textFamily: settings.textFamily
                        }
                    }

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

                        readonly property string displayValue: settings.dynamicAccentBaseColor === "auto" ? (settings.dynamicAccentResolvedBaseColor.length > 0 ? settings.dynamicAccentResolvedBaseColor.toUpperCase() : "AUTO") : settings.dynamicAccentBaseColor.toUpperCase()

                        // Assignments here would otherwise break the text binding for good,
                        // and in auto mode the field would stop following the resolved colour.
                        function showCurrent() {
                            text = Qt.binding(function() { return displayValue; });
                        }

                        function commit() {
                            const value = text.trim().toUpperCase();
                            // editingFinished also fires on a plain focus loss. In auto mode the
                            // field shows the resolved colour, which must not become a manual pick.
                            if (value.match(/^#[0-9A-F]{6}$/) && value !== displayValue)
                                settings.dynamicAccentBaseColorSelected(value);
                            showCurrent();
                        }

                        anchors.fill: parent
                        anchors.leftMargin: Tokens.padRow
                        anchors.rightMargin: Tokens.padRow
                        text: displayValue
                        color: settings.dynamicAccentBaseColor === "auto" ? settings.mutedTextColor : settings.textColor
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
            text: "Blur"
            textColor: settings.textColor
            textFamily: settings.textFamily
            topPadding: Tokens.space5 - Tokens.space3
        }

        SettingsRow {
            settings: appearancePage.settings
            iconName: "wind"
            title: "Background Blur"
            subtitle: settings.blurEnabled ? blurStrengthSlider.pendingValue + "% · " + settings.blurPassLabel(settings.blurPasses) : "Off"
            resetKeys: ["blurEnabled", "blurStrength", "blurPasses"]
            labelWidth: 0
            ToggleSwitch {
                checked: settings.blurEnabled
                onColor: settings.activeFillColor
                offColor: settings.offFillColor
                knobColor: settings.textColor
                onToggled: function(checked) {
                    settings.setBlurEnabled(checked);
                }
            }
        }

        SettingsSliderRow {
            id: blurStrengthSlider
            settings: appearancePage.settings
            iconName: "gauge"
            title: "Strength"
            value: settings.blurStrength
            from: 0
            to: 100
            unit: "%"
            readoutWidth: 30
            onCommitted: function(value) {
                settings.blurStrengthSelected(value);
                settings.scheduleBlurApply();
            }
        }

        SettingsRow {
            settings: appearancePage.settings
            iconName: "layers"
            title: "Passes"
            resetKeys: ["blurPasses"]
            contentSpacing: Tokens.space3

            SettingsSegmented {
                settings: appearancePage.settings
                options: settings.blurPassOptions
                current: settings.blurPasses
                onSelected: function(value) {
                    settings.blurPassesSelected(value);
                    settings.scheduleBlurApply();
                }
            }
        }

        SettingsSliderRow {
            settings: appearancePage.settings
            title: "Opacity"
            iconName: "eye-off"
            resetKeys: ["panelOpacity"]
            value: settings.panelOpacity
            from: 0
            to: 100
            unit: "%"
            readoutWidth: 30
            sliderEnabled: settings.uiStyle !== "classic"
            onCommitted: function(value) {
                settings.panelOpacitySelected(value);
            }
        }
    }
}
