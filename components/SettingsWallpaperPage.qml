import QtQuick

Column {
    id: wallpaperPage

    property var settings

    spacing: Tokens.space3

    SettingsRow {
        settings: wallpaperPage.settings
        iconName: "images"
        title: "Picker Style"
        resetKeys: ["wallpaperPickerStyle"]
        labelWidth: Tokens.settingsLabelWidth - Tokens.space0
        contentSpacing: Tokens.space3

        SettingsSegmented {
            settings: wallpaperPage.settings
            options: settings.wallpaperPickerStyleOptions
            current: settings.wallpaperPickerStyle
            onSelected: function(value) {
                settings.wallpaperPickerStyleSelected(value);
            }
        }
    }

SectionLabel {
        text: "Transition"
        textColor: settings.textColor
        textFamily: settings.textFamily
    }

    SettingsCard {
            width: parent.width
            height: Tokens.settingsRowHeight * 2 + Tokens.space5 + Tokens.space1
            fillColor: settings.cardColor

            Item {
                anchors.fill: parent
                anchors.leftMargin: Tokens.settingsRowInset
                anchors.rightMargin: Tokens.settingsRowInset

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
                            iconName: "replace"
                            iconColor: settings.textColor
                            iconSize: Tokens.iconSmall
                            opacity: 0.74
                        }

                        Column {
                            id: wallpaperTransitionText

                            anchors.left: wallpaperTransitionIcon.right
                            anchors.leftMargin: Tokens.settingsIconGap
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Tokens.space0

                            Row {
                                width: parent.width
                                spacing: Tokens.space1
                                Text {
                                    width: Math.min(implicitWidth, parent.width - transitionReset.width - parent.spacing)
                                    text: "Transition"
                                    color: settings.textColor
                                    font.family: settings.titleFamily
                                    font.weight: Tokens.weightEmphasis
                                    font.pixelSize: Tokens.textBodyLarge
                                    elide: Text.ElideRight
                                }
                                SettingsResetButton { id: transitionReset; settings: wallpaperPage.settings; keys: ["wallpaperTransitionType"] }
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

                                width: implicitWidth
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

    SettingsRow {
            settings: wallpaperPage.settings
            iconName: "hourglass"
            title: "Duration"
            resetKeys: ["wallpaperTransitionDuration"]
            labelWidth: Tokens.settingsLabelWidth - Tokens.space0
            contentSpacing: Tokens.space3

            SettingsSegmented {
                settings: wallpaperPage.settings
                options: settings.wallpaperTransitionDurationOptions
                current: settings.wallpaperTransitionDuration
                onSelected: function(value) {
                    settings.wallpaperTransitionDurationSelected(value);
                }
            }
        }

    SettingsRow {
            settings: wallpaperPage.settings
            iconName: "film"
            title: "FPS"
            resetKeys: ["wallpaperTransitionFps"]
            labelWidth: Tokens.settingsLabelWidth - Tokens.space0
            contentSpacing: Tokens.space3

            SettingsSegmented {
                settings: wallpaperPage.settings
                options: settings.wallpaperTransitionFpsOptions
                current: settings.wallpaperTransitionFps
                onSelected: function(value) {
                    settings.wallpaperTransitionFpsSelected(value);
                }
            }
        }

    Rectangle {
        width: parent.width
        height: Tokens.rowHeight
        radius: Tokens.radiusCard
        color: openPickerMouse.containsMouse ? wallpaperPage.settings.backgroundColorAlt : wallpaperPage.settings.cardColor
        border.width: Tokens.borderThin
        border.color: wallpaperPage.settings.softBorderColor

        Text {
            anchors.centerIn: parent
            text: "Open wallpaper deck  ↗"
            color: wallpaperPage.settings.textColor
            font.family: wallpaperPage.settings.textFamily
            font.pixelSize: Tokens.textBodyLarge
        }

        MouseArea {
            id: openPickerMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: wallpaperPage.settings.wallpaperPickerRequested()
        }
    }

    Rectangle {
        width: parent.width
        height: Tokens.rowHeight
        radius: Tokens.radiusCard
        color: organizeMouse.containsMouse ? wallpaperPage.settings.backgroundColorAlt : wallpaperPage.settings.cardColor
        border.width: Tokens.borderThin
        border.color: wallpaperPage.settings.softBorderColor

        Text {
            anchors.centerIn: parent
            text: "Organize Library  ↗"
            color: wallpaperPage.settings.textColor
            font.family: wallpaperPage.settings.textFamily
            font.pixelSize: Tokens.textBodyLarge
        }

        MouseArea {
            id: organizeMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: wallpaperPage.settings.wallpaperOrganizerRequested()
        }
    }

    Rectangle {
        visible: WallpaperOrganizerService.lastJournal !== ""
        width: parent.width
        height: Tokens.rowHeight
        radius: Tokens.radiusCard
        color: undoMouse.containsMouse ? wallpaperPage.settings.backgroundColorAlt : wallpaperPage.settings.cardColor
        border.width: Tokens.borderThin
        border.color: wallpaperPage.settings.softBorderColor

        Text {
            anchors.centerIn: parent
            text: "Undo Last Organize"
            color: wallpaperPage.settings.textColor
            font.family: wallpaperPage.settings.textFamily
            font.pixelSize: Tokens.textBodyLarge
        }

        MouseArea {
            id: undoMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: !WallpaperOrganizerService.busy
            cursorShape: Qt.PointingHandCursor
            onClicked: WallpaperOrganizerService.undo()
        }
    }

    SectionLabel {
        text: "Online Sources"
        textColor: settings.textColor
        textFamily: settings.textFamily
    }

    Repeater {
        model: OnlineWallpaperService.sources

        SettingsRow {
            id: onlineRow

            required property var modelData

            settings: wallpaperPage.settings
            title: modelData.label
            subtitle: wallpaperPage.onlineCaption(modelData)
            labelWidth: Tokens.settingsLabelWidth - Tokens.space0
            contentSpacing: Tokens.space3

            Rectangle {
                id: keyField

                visible: modelData.keyName.length > 0
                implicitWidth: 170
                implicitHeight: Tokens.controlMedium
                radius: Tokens.radiusTile
                color: wallpaperPage.settings.mutedCardColor
                border.width: keyInput.activeFocus ? Tokens.borderThin : 0
                border.color: wallpaperPage.settings.accentColor

                TextInput {
                    id: keyInput

                    anchors.fill: parent
                    anchors.leftMargin: Tokens.padRow
                    anchors.rightMargin: Tokens.padRow
                    text: wallpaperPage.keyFor(modelData)
                    echoMode: TextInput.Password
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                    color: wallpaperPage.settings.textColor
                    selectionColor: wallpaperPage.settings.activeFillColor
                    selectedTextColor: wallpaperPage.settings.textColor
                    font.family: wallpaperPage.settings.textFamily
                    font.pixelSize: Tokens.textSmall
                    verticalAlignment: TextInput.AlignVCenter
                    selectByMouse: true
                    clip: true
                    onEditingFinished: wallpaperPage.saveKey(modelData.keyName, text.trim())
                }

                Text {
                    anchors.fill: keyInput
                    visible: keyInput.text.length === 0 && !keyInput.activeFocus
                    text: modelData.keyName === "apod" ? "DEMO_KEY" : "API key"
                    color: wallpaperPage.settings.mutedTextColor
                    font.family: wallpaperPage.settings.textFamily
                    font.pixelSize: Tokens.textSmall
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
            }

            Text {
                id: keyLink

                visible: modelData.keyName.length > 0
                text: "Get key  ↗"
                color: keyLinkMouse.containsMouse ? wallpaperPage.settings.textColor : wallpaperPage.settings.mutedTextColor
                font.family: wallpaperPage.settings.textFamily
                font.weight: Tokens.weightBody
                font.pixelSize: Tokens.textSmall

                MouseArea {
                    id: keyLinkMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Qt.openUrlExternally(modelData.keyUrl)
                }
            }

            ToggleSwitch {
                checked: wallpaperPage.sourceEnabled(modelData.id)
                onColor: wallpaperPage.settings.activeFillColor
                offColor: wallpaperPage.settings.offFillColor
                knobColor: wallpaperPage.settings.textColor
                onToggled: function(on) {
                    wallpaperPage.setSourceEnabled(modelData.id, on);
                }
            }
        }
    }

    function sourceEnabled(id) {
        return (Preferences.wallpaperOnlineDisabled || []).indexOf(id) < 0;
    }

    function setSourceEnabled(id, enabled) {
        const disabled = (Preferences.wallpaperOnlineDisabled || []).filter(entry => entry !== id);
        if (!enabled)
            disabled.push(id);
        Preferences.set("wallpaperOnlineDisabled", disabled);
    }

    function keyFor(source) {
        if (!source.keyName)
            return "";
        const keys = Preferences.wallpaperOnlineKeys || {};
        return keys[source.keyName] || "";
    }

    function saveKey(name, value) {
        Preferences.set("wallpaperOnlineKeys", Object.assign({}, Preferences.wallpaperOnlineKeys || {}, { [name]: value }));
    }

    function onlineCaption(source) {
        if (source.keyRequired && keyFor(source).length === 0)
            return "Needs key";
        return source.search ? "Search" : "Daily / feed";
    }
}
