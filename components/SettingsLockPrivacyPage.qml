import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Bluetooth

Item {
    id: lockPrivacyPage
    required property var settings
    readonly property var pairedPresenceDevices: Bluetooth.devices.values.filter(d => d.paired || d.bonded)
    implicitHeight: content.implicitHeight

    Column {
        id: content
        width: parent.width
        spacing: Tokens.space3

        SectionLabel {
            text: "Lock"
            textColor: settings.textColor
            textFamily: settings.textFamily
        }

        SettingsCard {
            width: parent.width
            height: autoLockContent.implicitHeight + Tokens.space3 * 4
            fillColor: settings.cardColor

            Column {
                id: autoLockContent

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Tokens.settingsRowInset
                anchors.rightMargin: Tokens.settingsRowInset
                spacing: Tokens.space3

                Row {
                    width: parent.width
                    height: 30
                    spacing: Tokens.space2

                    Row {
                        width: parent.width - autoLockSwitch.width - Tokens.space2
                        height: parent.height
                        spacing: Tokens.settingsIconGap

                        SvgIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            iconName: "clock"
                            iconColor: settings.textColor
                            iconSize: Tokens.iconSmall
                            opacity: 0.74
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - Tokens.iconSmall - Tokens.settingsIconGap
                            spacing: Tokens.space0

                            Row {
                                width: parent.width
                                spacing: Tokens.space1
                                Text {
                                    width: Math.min(implicitWidth, parent.width - autoLockReset.width - parent.spacing)
                                    text: "Auto Lock"
                                    color: settings.textColor
                                    font.family: settings.titleFamily
                                    font.weight: Tokens.weightEmphasis
                                    font.pixelSize: Tokens.textBodyLarge
                                }
                                SettingsResetButton { id: autoLockReset; settings: lockPrivacyPage.settings; keys: ["autoLockEnabled", "autoLockTimeout"] }
                            }

                            Text {
                                text: {
                                    if (!settings.autoLockEnabled)
                                        return "Off · the session still locks before sleep";
                                    const seconds = settings.autoLockTimeout;
                                    const amount = seconds % 3600 === 0 ? seconds / 3600 : seconds / 60;
                                    const unit = seconds % 3600 === 0 ? "hour" : "minute";
                                    return "Locks after " + amount + " " + unit + (amount === 1 ? "" : "s") + " without input";
                                }
                                color: settings.mutedTextColor
                                font.family: settings.textFamily
                                font.weight: Tokens.weightBody
                                font.pixelSize: Tokens.textSmall
                                elide: Text.ElideRight
                                width: parent.width
                            }
                        }
                    }

                    ToggleSwitch {
                        id: autoLockSwitch

                        anchors.verticalCenter: parent.verticalCenter
                        checked: settings.autoLockEnabled
                        onColor: settings.activeFillColor
                        offColor: settings.offFillColor
                        knobColor: settings.textColor
                        onToggled: function(checked) {
                            settings.setAutoLockEnabled(checked);
                        }
                    }
                }

                Grid {
                    id: autoLockTimeoutGrid

                    width: parent.width
                    // Two rows of pills; keep in sync with PillButton.implicitHeight.
                    height: 28 * 2 + rowSpacing
                    columns: 4
                    columnSpacing: Tokens.space2
                    rowSpacing: Tokens.space2
                    visible: settings.autoLockEnabled

                    Repeater {
                        model: settings.autoLockTimeoutOptions

                        PillButton {
                            required property var modelData

                            width: (autoLockTimeoutGrid.width - autoLockTimeoutGrid.columnSpacing * 3) / 4
                            label: modelData.label
                            selected: settings.autoLockTimeout === modelData.value
                            interactive: true
                            selectedColor: settings.activeFillColor
                            backgroundColor: settings.mutedCardColor
                            selectedTextColor: settings.textColor
                            mutedTextColor: settings.mutedTextColor
                            textFamily: settings.textFamily
                            textSize: Tokens.textSmall
                            onClicked: settings.setAutoLockTimeout(modelData.value)
                        }
                    }
                }
            }
        }

        SettingsCard {
            width: parent.width
            height: 138
            fillColor: settings.cardColor

            Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Tokens.settingsRowInset
                anchors.rightMargin: Tokens.settingsRowInset
                spacing: Tokens.space3

                Row {
                    width: parent.width
                    height: 30
                    spacing: Tokens.settingsIconGap

                    SvgIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "laptop"
                        iconColor: settings.textColor
                        iconSize: Tokens.iconSmall
                        opacity: 0.74
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - Tokens.iconSmall - Tokens.settingsIconGap
                        spacing: Tokens.space0

                        Row {
                            width: parent.width
                            spacing: Tokens.space1
                            Text {
                                width: Math.min(implicitWidth, parent.width - lidCloseReset.width - parent.spacing)
                                text: "Lid Close Action"
                                color: settings.textColor
                                font.family: settings.titleFamily
                                font.weight: Tokens.weightEmphasis
                                font.pixelSize: Tokens.textBodyLarge
                                elide: Text.ElideRight
                            }
                            SettingsResetButton { id: lidCloseReset; settings: lockPrivacyPage.settings; keys: ["lidCloseAction"] }
                        }

                        Text {
                            text: {
                                switch (settings.lidCloseAction) {
                                case "lock-suspend":
                                    return "Lock, then suspend";
                                case "lock-display-off":
                                    return "Lock, then turn the display off";
                                case "lock":
                                    return "Lock the session";
                                case "none":
                                    return "Do nothing";
                                default:
                                    return "Lock, then suspend";
                                }
                            }
                            color: settings.mutedTextColor
                            font.family: settings.textFamily
                            font.weight: Tokens.weightBody
                            font.pixelSize: Tokens.textSmall
                        }
                    }
                }

                Grid {
                    id: lidCloseActionGrid

                    width: parent.width
                    // Two rows of pills; keep in sync with PillButton.implicitHeight.
                    height: 28 * 2 + rowSpacing
                    columns: 2
                    columnSpacing: Tokens.space2
                    rowSpacing: Tokens.space2

                    Repeater {
                        model: settings.lidCloseActionOptions

                        PillButton {
                            required property var modelData

                            width: (lidCloseActionGrid.width - lidCloseActionGrid.columnSpacing) / 2
                            label: modelData.label
                            selected: settings.lidCloseAction === modelData.value
                            interactive: true
                            selectedColor: settings.activeFillColor
                            backgroundColor: settings.mutedCardColor
                            selectedTextColor: settings.textColor
                            mutedTextColor: settings.mutedTextColor
                            textFamily: settings.textFamily
                            textSize: Tokens.textSmall
                            onClicked: settings.setLidCloseAction(modelData.value)
                        }
                    }
                }
            }
        }

        SettingsCard {
            width: parent.width
            height: presenceLockContent.implicitHeight + Tokens.space3 * 4
            fillColor: settings.cardColor

            Column {
                id: presenceLockContent

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Tokens.settingsRowInset
                anchors.rightMargin: Tokens.settingsRowInset
                spacing: Tokens.space3

                Row {
                    width: parent.width
                    height: 30
                    spacing: Tokens.space2

                    Row {
                        width: parent.width - presenceLockSwitch.width - Tokens.space2
                        height: parent.height
                        spacing: Tokens.settingsIconGap

                        SvgIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            iconName: "radar"
                            iconColor: settings.textColor
                            iconSize: Tokens.iconSmall
                            opacity: 0.74
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - Tokens.iconSmall - Tokens.settingsIconGap
                            spacing: Tokens.space0

                            Text {
                                text: "Proximity Lock"
                                color: settings.textColor
                                font.family: settings.titleFamily
                                font.weight: Tokens.weightEmphasis
                                font.pixelSize: Tokens.textBodyLarge
                            }

                            Text {
                                text: {
                                    if (!settings.presenceLockEnabled)
                                        return "Lock when your phone leaves";
                                    if (settings.presenceLockDevice === "")
                                        return "Choose a paired device";
                                    if (!PresenceLockService.present)
                                        return "Device is not paired";
                                    const device = pairedPresenceDevices.find(d => d.address.toUpperCase() === settings.presenceLockDevice);
                                    const name = device ? device.name : settings.presenceLockDevice;
                                    if (settings.presenceLockBleEnabled)
                                        return PresenceLockService.bleRssiKnown
                                            ? "Watching " + name + " · " + PresenceLockService.bleRssi + " dBm"
                                            : "No BLE signal from " + name;
                                    if (!PresenceLockService.connected)
                                        return "Not connected — not protecting";
                                    return "Watching " + name;
                                }
                                color: settings.mutedTextColor
                                font.family: settings.textFamily
                                font.weight: Tokens.weightBody
                                font.pixelSize: Tokens.textSmall
                                elide: Text.ElideRight
                                width: parent.width
                            }
                        }
                    }

                    ToggleSwitch {
                        id: presenceLockSwitch

                        anchors.verticalCenter: parent.verticalCenter
                        checked: settings.presenceLockEnabled
                        onColor: settings.activeFillColor
                        offColor: settings.offFillColor
                        knobColor: settings.textColor
                        onToggled: function(checked) {
                            settings.setPresenceLockEnabled(checked);
                        }
                    }
                }

                Column {
                    width: parent.width
                    spacing: Tokens.space2
                    visible: settings.presenceLockEnabled

                    Grid {
                        id: presenceDeviceGrid

                        width: parent.width
                        columns: 2
                        columnSpacing: Tokens.space2
                        rowSpacing: Tokens.space2
                        height: Math.ceil(pairedPresenceDevices.length / 2) * 28
                            + Math.max(0, Math.ceil(pairedPresenceDevices.length / 2) - 1) * rowSpacing
                        visible: pairedPresenceDevices.length > 0

                        Repeater {
                            model: pairedPresenceDevices

                            PillButton {
                                required property var modelData

                                width: (presenceDeviceGrid.width - presenceDeviceGrid.columnSpacing) / 2
                                label: modelData.name
                                selected: modelData.address.toUpperCase() === settings.presenceLockDevice
                                interactive: true
                                selectedColor: settings.activeFillColor
                                backgroundColor: settings.mutedCardColor
                                selectedTextColor: settings.textColor
                                mutedTextColor: settings.mutedTextColor
                                textFamily: settings.textFamily
                                textSize: Tokens.textSmall
                                onClicked: settings.setPresenceLockDevice(selected ? "" : modelData.address.toUpperCase())
                            }
                        }
                    }

                    Text {
                        visible: pairedPresenceDevices.length === 0
                        text: "Pair your phone in the Bluetooth tab first"
                        color: settings.mutedTextColor
                        font.family: settings.textFamily
                        font.weight: Tokens.weightBody
                        font.pixelSize: Tokens.textSmall
                    }
                }

                Row {
                    width: parent.width
                    height: 30
                    spacing: Tokens.space2
                    visible: settings.presenceLockEnabled && settings.presenceLockDevice !== ""

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - presenceDistanceSwitch.width - Tokens.space2
                        spacing: Tokens.space0

                        Row {
                            width: parent.width
                            spacing: Tokens.space1
                            Text {
                                width: Math.min(implicitWidth, parent.width - bleLockReset.width - parent.spacing)
                                text: "BLE distance lock"
                                color: settings.textColor
                                font.family: settings.textFamily
                                font.weight: Tokens.weightEmphasis
                                font.pixelSize: Tokens.textBody
                                elide: Text.ElideRight
                            }
                            SettingsResetButton { id: bleLockReset; settings: lockPrivacyPage.settings; keys: ["presenceLockBleEnabled", "presenceLockBleThreshold"] }
                        }

                        Text {
                            text: "Limit " + settings.presenceLockBleThreshold + " dBm"
                                + (PresenceLockService.bleRssiKnown
                                    ? " · now " + PresenceLockService.bleRssi
                                    : " · needs a BLE advertiser app on the phone")
                            color: settings.mutedTextColor
                            font.family: settings.textFamily
                            font.weight: Tokens.weightBody
                            font.pixelSize: Tokens.textSmall
                            width: parent.width
                            elide: Text.ElideRight
                        }
                    }

                    ToggleSwitch {
                        id: presenceDistanceSwitch

                        anchors.verticalCenter: parent.verticalCenter
                        checked: settings.presenceLockBleEnabled
                        onColor: settings.activeFillColor
                        offColor: settings.offFillColor
                        knobColor: settings.textColor
                        onToggled: function(checked) {
                            settings.setPresenceLockBleEnabled(checked);
                        }
                    }
                }

                Row {
                    width: parent.width
                    height: 28
                    spacing: Tokens.space2
                    visible: settings.presenceLockEnabled && settings.presenceLockDevice !== ""
                        && settings.presenceLockBleEnabled

                    PillButton {
                        width: 36
                        label: "−"
                        interactive: true
                        selectedColor: settings.activeFillColor
                        backgroundColor: settings.mutedCardColor
                        selectedTextColor: settings.textColor
                        mutedTextColor: settings.mutedTextColor
                        textFamily: settings.textFamily
                        textSize: Tokens.textSmall
                        onClicked: settings.setPresenceLockBleThreshold(settings.presenceLockBleThreshold - 1)
                    }

                    PillButton {
                        width: 36
                        label: "+"
                        interactive: true
                        selectedColor: settings.activeFillColor
                        backgroundColor: settings.mutedCardColor
                        selectedTextColor: settings.textColor
                        mutedTextColor: settings.mutedTextColor
                        textFamily: settings.textFamily
                        textSize: Tokens.textSmall
                        onClicked: settings.setPresenceLockBleThreshold(settings.presenceLockBleThreshold + 1)
                    }

                    PillButton {
                        width: parent.width - 36 * 2 - parent.spacing * 2
                        label: "Use Current Signal"
                        interactive: PresenceLockService.bleRssiKnown
                        opacity: PresenceLockService.bleRssiKnown ? 1 : 0.5
                        selectedColor: settings.activeFillColor
                        backgroundColor: settings.mutedCardColor
                        selectedTextColor: settings.textColor
                        mutedTextColor: settings.mutedTextColor
                        textFamily: settings.textFamily
                        textSize: Tokens.textSmall
                        onClicked: settings.setPresenceLockBleThreshold(PresenceLockService.bleRssi)
                    }
                }
            }
        }

        SectionLabel {
            text: "Privacy"
            textColor: settings.textColor
            textFamily: settings.textFamily
            topPadding: Tokens.space5 - Tokens.space3
        }

        SettingsCard {
            width: parent.width
            height: privacyContent.implicitHeight + Tokens.space3 * 4
            fillColor: settings.cardColor

            Column {
                id: privacyContent

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Tokens.settingsRowInset
                anchors.rightMargin: Tokens.settingsRowInset
                spacing: Tokens.space3

                Row {
                    width: parent.width
                    height: 30
                    spacing: Tokens.space2

                    Row {
                        width: parent.width - privacySwitch.width - Tokens.space2
                        height: parent.height
                        spacing: Tokens.settingsIconGap

                        SvgIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            iconName: "eye-off"
                            iconColor: settings.textColor
                            iconSize: Tokens.iconSmall
                            opacity: 0.74
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - Tokens.iconSmall - Tokens.settingsIconGap
                            spacing: Tokens.space0

                            Text {
                                text: "Privacy Mode"
                                color: settings.textColor
                                font.family: settings.titleFamily
                                font.weight: Tokens.weightEmphasis
                                font.pixelSize: Tokens.textBodyLarge
                            }

                            Text {
                                width: parent.width
                                text: "Hides notification text, clipboard entries, the playing track and the window covers below"
                                color: settings.mutedTextColor
                                font.family: settings.textFamily
                                font.weight: Tokens.weightBody
                                font.pixelSize: Tokens.textSmall
                                elide: Text.ElideRight
                            }
                        }
                    }

                    ToggleSwitch {
                        id: privacySwitch

                        anchors.verticalCenter: parent.verticalCenter
                        checked: PrivacyModeService.enabled
                        onColor: settings.activeFillColor
                        offColor: settings.offFillColor
                        knobColor: settings.textColor
                        onToggled: function(checked) {
                            PrivacyModeService.enabled = checked;
                        }
                    }
                }

                Row {
                    width: parent.width
                    height: 30
                    spacing: Tokens.space2

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - coverAddButton.width - Tokens.space2
                        spacing: Tokens.space0

                        Text {
                            text: "Window Covers"
                            color: settings.textColor
                            font.family: settings.titleFamily
                            font.weight: Tokens.weightEmphasis
                            font.pixelSize: Tokens.textBody
                        }

                        Text {
                            width: parent.width
                            text: PrivacyModeService.pickMessage.length > 0 ? PrivacyModeService.pickMessage
                                : "Drag over part of a window to black it out in screen shares and screenshots"
                            color: PrivacyModeService.pickMessage.length > 0 ? settings.textColor : settings.mutedTextColor
                            font.family: settings.textFamily
                            font.weight: Tokens.weightBody
                            font.pixelSize: Tokens.textSmall
                            elide: Text.ElideRight
                        }
                    }

                    PillButton {
                        id: coverAddButton

                        anchors.verticalCenter: parent.verticalCenter
                        width: 84
                        label: "Add"
                        interactive: true
                        selected: false
                        selectedColor: settings.activeFillColor
                        backgroundColor: settings.mutedCardColor
                        selectedTextColor: settings.textColor
                        mutedTextColor: settings.mutedTextColor
                        textFamily: settings.textFamily
                        textSize: Tokens.textSmall
                        onClicked: PrivacyModeService.startPick()
                    }
                }

                Row {
                    width: parent.width
                    height: 30
                    spacing: Tokens.space2

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - coversOnScreenSwitch.width - Tokens.space2
                        spacing: Tokens.space0

                        Row {
                            width: parent.width
                            spacing: Tokens.space1
                            Text {
                                width: Math.min(implicitWidth, parent.width - coversOnScreenReset.width - parent.spacing)
                                text: "Cover on This Screen Too"
                                color: settings.textColor
                                font.family: settings.titleFamily
                                font.weight: Tokens.weightEmphasis
                                font.pixelSize: Tokens.textBody
                                elide: Text.ElideRight
                            }
                            SettingsResetButton { id: coversOnScreenReset; settings: lockPrivacyPage.settings; keys: ["privacyCoversOnScreen"] }
                        }

                        Text {
                            width: parent.width
                            text: PrivacyModeService.coversOnScreen ? "Covers are painted over the window here as well"
                                : "Off · you keep seeing the window, only captures are blacked out"
                            color: settings.mutedTextColor
                            font.family: settings.textFamily
                            font.weight: Tokens.weightBody
                            font.pixelSize: Tokens.textSmall
                            elide: Text.ElideRight
                        }
                    }

                    ToggleSwitch {
                        id: coversOnScreenSwitch

                        anchors.verticalCenter: parent.verticalCenter
                        checked: PrivacyModeService.coversOnScreen
                        onColor: settings.activeFillColor
                        offColor: settings.offFillColor
                        knobColor: settings.textColor
                        onToggled: function(checked) {
                            PrivacyModeService.coversOnScreen = checked;
                        }
                    }
                }

                Repeater {
                    model: PrivacyModeService.covers

                    Row {
                        id: coverRow

                        required property var modelData
                        required property int index

                        width: privacyContent.width
                        height: Tokens.controlMedium
                        spacing: Tokens.space2

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - coverTitleField.width - coverRemoveButton.width - Tokens.space2 * 2
                            spacing: Tokens.space0

                            Text {
                                width: parent.width
                                text: coverRow.modelData.appClass
                                textFormat: Text.PlainText
                                color: settings.textColor
                                font.family: settings.textFamily
                                font.weight: Tokens.weightEmphasis
                                font.pixelSize: Tokens.textBody
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: PrivacyModeService.describe(coverRow.modelData)
                                color: settings.mutedTextColor
                                font.family: settings.textFamily
                                font.weight: Tokens.weightBody
                                font.pixelSize: Tokens.textSmall
                                elide: Text.ElideRight
                            }
                        }

                        Rectangle {
                            id: coverTitleField

                            anchors.verticalCenter: parent.verticalCenter
                            width: 190
                            height: Tokens.controlMedium
                            radius: Tokens.radiusTile
                            color: settings.mutedCardColor
                            border.width: coverTitleInput.activeFocus ? Tokens.borderThin : 0
                            border.color: settings.accentColor

                            TextInput {
                                id: coverTitleInput

                                anchors.fill: parent
                                anchors.leftMargin: Tokens.padRow
                                anchors.rightMargin: Tokens.padRow
                                text: coverRow.modelData.title
                                color: settings.textColor
                                selectionColor: settings.activeFillColor
                                selectedTextColor: settings.textColor
                                font.family: settings.textFamily
                                font.pixelSize: Tokens.textSmall
                                verticalAlignment: TextInput.AlignVCenter
                                maximumLength: 80
                                selectByMouse: true
                                clip: true
                                // The rule list is rebuilt when a rule changes,
                                // taking this row with it, so the change waits
                                // until the handler has returned.
                                onEditingFinished: Qt.callLater(PrivacyModeService.setCoverTitle, coverRow.index, text.trim())
                            }

                            Text {
                                anchors.fill: coverTitleInput
                                visible: coverTitleInput.text.length === 0 && !coverTitleInput.activeFocus
                                text: "Any window title"
                                color: settings.mutedTextColor
                                font.family: settings.textFamily
                                font.pixelSize: Tokens.textSmall
                                verticalAlignment: Text.AlignVCenter
                                elide: Text.ElideRight
                            }
                        }

                        PillButton {
                            id: coverRemoveButton

                            anchors.verticalCenter: parent.verticalCenter
                            width: 84
                            label: "Remove"
                            interactive: true
                            selected: false
                            selectedColor: settings.activeFillColor
                            backgroundColor: settings.mutedCardColor
                            selectedTextColor: settings.textColor
                            mutedTextColor: settings.mutedTextColor
                            textFamily: settings.textFamily
                            textSize: Tokens.textSmall
                            onClicked: Qt.callLater(PrivacyModeService.removeCover, coverRow.index)
                        }
                    }
                }
            }
        }
    }
}
