import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: systemPage
    required property var settings
    implicitHeight: content.implicitHeight

    Column {
        id: content
        width: parent.width
        spacing: Tokens.space3

        SectionLabel {
            text: "Power"
            textColor: settings.textColor
            textFamily: settings.textFamily
        }

        SettingsCard {
            width: parent.width
            height: performanceContent.implicitHeight + Tokens.space3 * 4
            fillColor: settings.cardColor

            Column {
                id: performanceContent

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
                        iconName: PowerProfileService.icon
                        iconColor: settings.textColor
                        iconSize: Tokens.iconSmall
                        opacity: 0.74
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - Tokens.iconSmall - Tokens.settingsIconGap
                        spacing: Tokens.space0

                        Text {
                            text: "Performance Mode"
                            color: settings.textColor
                            font.family: settings.titleFamily
                            font.weight: Tokens.weightEmphasis
                            font.pixelSize: Tokens.textBodyLarge
                        }

                        Text {
                            text: PowerProfileService.available ? PowerProfileService.label : "Not available on this device"
                            color: settings.mutedTextColor
                            font.family: settings.textFamily
                            font.weight: Tokens.weightBody
                            font.pixelSize: Tokens.textSmall
                        }
                    }
                }

                Grid {
                    id: performanceGrid

                    width: parent.width
                    visible: PowerProfileService.available
                    // Rows of pills; keep in sync with PillButton.implicitHeight.
                    height: 28 * Math.ceil(PowerProfileService.choices.length / 2) + rowSpacing * (Math.ceil(PowerProfileService.choices.length / 2) - 1)
                    columns: 2
                    columnSpacing: Tokens.space2
                    rowSpacing: Tokens.space2

                    Repeater {
                        model: PowerProfileService.choices

                        PillButton {
                            required property string modelData

                            width: (performanceGrid.width - performanceGrid.columnSpacing) / 2
                            label: PowerProfileService.labelFor(modelData)
                            selected: PowerProfileService.profile === modelData
                            interactive: true
                            selectedColor: settings.activeFillColor
                            backgroundColor: settings.mutedCardColor
                            selectedTextColor: settings.textColor
                            mutedTextColor: settings.mutedTextColor
                            textFamily: settings.textFamily
                            textSize: Tokens.textSmall
                            onClicked: PowerProfileService.setProfile(modelData)
                        }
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

        SettingsRow {
            settings: systemPage.settings
            height: Tokens.settingsRowHeight + Tokens.space3
            iconName: "rocket"
            title: "Login Splash"
            subtitle: "Covers the screen while the shell loads after login"
            labelWidth: 0

            PillButton {
                Layout.preferredWidth: 84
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

        SectionLabel {
            text: "Sounds"
            textColor: settings.textColor
            textFamily: settings.textFamily
            topPadding: Tokens.space5 - Tokens.space3
        }

        SettingsRow {
            settings: systemPage.settings
            iconName: "volume-2"
            title: "Sounds"
            subtitle: "Play sound effects from the shell"
            resetKeys: ["soundsEnabled"]
            labelWidth: 0
            ToggleSwitch {
                checked: settings.soundsEnabled
                onColor: settings.activeFillColor
                offColor: settings.offFillColor
                knobColor: settings.textColor
                onToggled: function(checked) {
                    settings.setSoundPreference("soundsEnabled", checked);
                }
            }
        }

        SettingsRow {
            settings: systemPage.settings
            height: Tokens.settingsRowHeight + Tokens.space3
            enabled: settings.soundsEnabled
            opacity: settings.soundsEnabled ? 1 : 0.5
            iconName: "bell-ring"
            title: "Notification Sounds"
            subtitle: "Chime on new notifications, muted by Do Not Disturb"
            resetKeys: ["soundAlertsEnabled"]
            labelWidth: 0

            PillButton {
                Layout.preferredWidth: 72
                label: "Preview"
                interactive: true
                selected: false
                selectedColor: settings.activeFillColor
                backgroundColor: settings.mutedCardColor
                selectedTextColor: settings.textColor
                mutedTextColor: settings.mutedTextColor
                textFamily: settings.textFamily
                textSize: Tokens.textSmall
                onClicked: SoundService.preview("notification")
            }

            ToggleSwitch {
                checked: settings.soundAlertsEnabled
                onColor: settings.activeFillColor
                offColor: settings.offFillColor
                knobColor: settings.textColor
                onToggled: function(checked) {
                    settings.setSoundPreference("soundAlertsEnabled", checked);
                }
            }
        }

        SettingsRow {
            settings: systemPage.settings
            height: Tokens.settingsRowHeight + Tokens.space3
            enabled: settings.soundsEnabled
            opacity: settings.soundsEnabled ? 1 : 0.5
            iconName: "monitor-speaker"
            title: "System Sounds"
            subtitle: "Charger, low battery and Bluetooth devices"
            resetKeys: ["soundSystemEnabled"]
            labelWidth: 0

            PillButton {
                Layout.preferredWidth: 72
                label: "Preview"
                interactive: true
                selected: false
                selectedColor: settings.activeFillColor
                backgroundColor: settings.mutedCardColor
                selectedTextColor: settings.textColor
                mutedTextColor: settings.mutedTextColor
                textFamily: settings.textFamily
                textSize: Tokens.textSmall
                onClicked: SoundService.preview("power-plug")
            }

            ToggleSwitch {
                checked: settings.soundSystemEnabled
                onColor: settings.activeFillColor
                offColor: settings.offFillColor
                knobColor: settings.textColor
                onToggled: function(checked) {
                    settings.setSoundPreference("soundSystemEnabled", checked);
                }
            }
        }

        SettingsRow {
            settings: systemPage.settings
            height: Tokens.settingsRowHeight + Tokens.space3
            enabled: settings.soundsEnabled
            opacity: settings.soundsEnabled ? 1 : 0.5
            iconName: "mouse-pointer-click"
            title: "Interface Feedback"
            subtitle: "Volume slider, window and wallpaper drags"
            resetKeys: ["soundFeedbackEnabled"]
            labelWidth: 0

            PillButton {
                Layout.preferredWidth: 72
                label: "Preview"
                interactive: true
                selected: false
                selectedColor: settings.activeFillColor
                backgroundColor: settings.mutedCardColor
                selectedTextColor: settings.textColor
                mutedTextColor: settings.mutedTextColor
                textFamily: settings.textFamily
                textSize: Tokens.textSmall
                onClicked: SoundService.preview("volume-change")
            }

            ToggleSwitch {
                checked: settings.soundFeedbackEnabled
                onColor: settings.activeFillColor
                offColor: settings.offFillColor
                knobColor: settings.textColor
                onToggled: function(checked) {
                    settings.setSoundPreference("soundFeedbackEnabled", checked);
                }
            }
        }
    }
}
