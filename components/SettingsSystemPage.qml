import QtQuick
import QtQuick.Controls
import Quickshell.Bluetooth

Item {
    required property var settings
    readonly property var pairedPresenceDevices: Bluetooth.devices.values.filter(d => d.paired || d.bonded)

    // Two manually positioned sections separated by one space5 gap.
    // Keep in sync with the `y` binding on inputProfiles below.
    implicitHeight: systemContent.implicitHeight + inputProfiles.implicitHeight + Tokens.space5

    Column {
        id: systemContent

        width: parent.width
        spacing: Tokens.space3
        visible: settings.selectedSettingsTab === 2

        SectionLabel {
            text: "Cursor"
            textColor: settings.textColor
            textFamily: settings.textFamily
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

        SectionLabel {
            text: "Power"
            textColor: settings.textColor
            textFamily: settings.textFamily
            topPadding: Tokens.space5 - Tokens.space3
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
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                spacing: Tokens.space3

                Row {
                    width: parent.width
                    height: 30
                    spacing: Tokens.space2

                    SvgIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "timer"
                        iconSize: Tokens.iconSmall
                        opacity: 0.74
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - Tokens.iconSmall - Tokens.space2 - autoLockSwitch.width - Tokens.space2
                        spacing: Tokens.space0

                        Text {
                            text: "Auto Lock"
                            color: settings.textColor
                            font.family: settings.titleFamily
                            font.weight: Tokens.weightEmphasis
                            font.pixelSize: Tokens.textBodyLarge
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
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                spacing: Tokens.space3

                Row {
                    width: parent.width
                    height: 30
                    spacing: Tokens.space2

                    SvgIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "moon"
                        iconSize: Tokens.iconSmall
                        opacity: 0.74
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - Tokens.iconSmall - Tokens.space2
                        spacing: Tokens.space0

                        Text {
                            text: "Lid Close Action"
                            color: settings.textColor
                            font.family: settings.titleFamily
                            font.weight: Tokens.weightEmphasis
                            font.pixelSize: Tokens.textBodyLarge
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
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                spacing: Tokens.space3

                Row {
                    width: parent.width
                    height: 30
                    spacing: Tokens.space2

                    SvgIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "shield-check"
                        iconSize: Tokens.iconSmall
                        opacity: 0.74
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - Tokens.iconSmall - Tokens.space2 - presenceLockSwitch.width - Tokens.space2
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

                        Text {
                            text: "BLE distance lock"
                            color: settings.textColor
                            font.family: settings.textFamily
                            font.weight: Tokens.weightEmphasis
                            font.pixelSize: Tokens.textBody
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
            text: "Startup"
            textColor: settings.textColor
            textFamily: settings.textFamily
            topPadding: Tokens.space5 - Tokens.space3
        }

        SettingsCard {
            width: parent.width
            height: 66
            fillColor: settings.cardColor

            Row {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                height: 30
                spacing: Tokens.space2

                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "rocket"
                    iconSize: Tokens.iconSmall
                    opacity: 0.74
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - Tokens.iconSmall - splashPreviewButton.width - Tokens.space2 * 2
                    spacing: Tokens.space0

                    Text {
                        width: parent.width
                        text: "Login Splash"
                        color: settings.textColor
                        font.family: settings.titleFamily
                        font.weight: Tokens.weightEmphasis
                        font.pixelSize: Tokens.textBodyLarge
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        text: "Covers the screen while the shell loads after login"
                        color: settings.mutedTextColor
                        font.family: settings.textFamily
                        font.weight: Tokens.weightBody
                        font.pixelSize: Tokens.textSmall
                        elide: Text.ElideRight
                    }
                }

                PillButton {
                    id: splashPreviewButton

                    anchors.verticalCenter: parent.verticalCenter
                    width: 84
                    label: "Preview"
                    interactive: true
                    selected: false
                    selectedColor: settings.activeFillColor
                    backgroundColor: settings.mutedCardColor
                    selectedTextColor: settings.textColor
                    mutedTextColor: settings.mutedTextColor
                    textFamily: settings.textFamily
                    textSize: Tokens.textSmall
                    onClicked: settings.previewSplash()
                }
            }
        }
    }

    SettingsInputProfiles {
        id: inputProfiles

        y: systemContent.implicitHeight + Tokens.space5
        width: parent.width
        visible: settings.selectedSettingsTab === 2
        settings: parent.settings
    }
}
