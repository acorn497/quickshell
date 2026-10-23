import QtQuick

Item {
    id: inputPage
    required property var settings
    implicitHeight: content.implicitHeight

    Column {
        id: content
        width: parent.width
        spacing: Tokens.space3

        SectionLabel {
            text: "Cursor"
            textColor: settings.textColor
            textFamily: settings.textFamily
        }

        SettingsSliderRow {
            settings: inputPage.settings
            title: "Cursor Size"; iconName: "mouse-pointer-2"
            subtitle: "Bibata Modern Classic · 16–48 px"
            resetKeys: ["cursorSize"]
            value: settings.cursorSize
            from: 16
            to: 48
            step: 2
            unit: " px"
            minLabel: "16"
            minLabelWidth: 24
            readoutWidth: 42
            expanded: true
            commitOnCancel: false
            onCommitted: function(value) {
                settings.cursorSizeSelected(value);
                settings.applyCursorSize(value);
            }
        }

        SettingsRow {
            settings: inputPage.settings
            iconName: "mouse-pointer-ban"
            title: "No Cursor Warps"
            subtitle: "Set cursor:no_warps at runtime"
            resetKeys: ["hyprlandCursorNoWarps"]
            labelWidth: 0
            ToggleSwitch {
                checked: settings.hyprlandCursorNoWarps
                onColor: settings.activeFillColor
                offColor: settings.offFillColor
                knobColor: settings.textColor
                onToggled: function(checked) {
                    settings.setHyprlandCursorNoWarps(checked);
                }
            }
        }

        SettingsInputProfiles {
            width: parent.width
            settings: inputPage.settings
        }

        SettingsKeybindingsPage {
            width: parent.width
            settings: inputPage.settings
        }
    }
}
