import QtQuick
import QtQuick.Controls

Item {
    id: motionPage
    required property var settings
    implicitHeight: content.implicitHeight

    Column {
        id: content
        width: parent.width
        spacing: Tokens.space3

        SectionLabel {
            text: "Motion"
            textColor: settings.textColor
            textFamily: settings.textFamily
        }

        SettingsRow {
            settings: motionPage.settings
            iconName: "wind"
            title: "Animation Speed"
            resetKeys: ["motionLevel"]
            labelWidth: Tokens.settingsWideLabelWidth
            contentSpacing: Tokens.space3
            SettingsSegmented {
                settings: motionPage.settings
                options: settings.motionOptions
                current: settings.motionLevel
                onSelected: function(value) {
                    settings.motionLevelSelected(value);
                }
            }
        }

        SettingsRow {
            settings: motionPage.settings
            iconName: "unfold-vertical"
            title: "Expand / Collapse Speed"
            subtitle: settings.barResizeDuration > 0 ? "Custom " + settings.barResizeDuration + " ms" : "Auto — follows Animation Speed"
            resetKeys: ["barResizeDuration"]
            labelWidth: 0
            ToggleSwitch {
                checked: settings.barResizeDuration > 0
                onColor: settings.activeFillColor
                offColor: settings.offFillColor
                knobColor: settings.textColor
                onToggled: function(checked) {
                    settings.setBarResizeDurationEnabled(checked);
                }
            }
        }

        SettingsSliderRow {
            settings: motionPage.settings
            title: "Duration"; iconName: "hourglass"
            value: settings.barResizeDuration
            from: 80
            to: 400
            unit: " ms"
            readoutWidth: 46
            sliderEnabled: settings.barResizeDuration > 0
            opacity: settings.barResizeDuration > 0 ? 1 : 0.5
            onCommitted: function(value) {
                settings.barResizeDurationSelected(value);
            }
        }

        SettingsRow {
            settings: motionPage.settings
            iconName: "zap"
            title: "Entrance Speed"
            subtitle: settings.modalEnterDuration > 0 ? "Custom " + settings.modalEnterDuration + " ms" : "Auto — follows Animation Speed"
            resetKeys: ["modalEnterDuration"]
            labelWidth: 0
            ToggleSwitch {
                checked: settings.modalEnterDuration > 0
                onColor: settings.activeFillColor
                offColor: settings.offFillColor
                knobColor: settings.textColor
                onToggled: function(checked) {
                    settings.setModalEnterDurationEnabled(checked);
                }
            }
        }

        SettingsSliderRow {
            settings: motionPage.settings
            title: "Duration"; iconName: "hourglass"
            value: settings.modalEnterDuration
            from: 100
            to: 400
            unit: " ms"
            readoutWidth: 46
            sliderEnabled: settings.modalEnterDuration > 0
            opacity: settings.modalEnterDuration > 0 ? 1 : 0.5
            onCommitted: function(value) {
                settings.modalEnterDurationSelected(value);
            }
        }
    }
}
