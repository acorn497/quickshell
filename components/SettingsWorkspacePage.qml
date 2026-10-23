import QtQuick

Item {
    id: workspacePage
    required property var settings

    implicitHeight: content.implicitHeight

    Column {
        id: content

        width: parent.width
        spacing: Tokens.space3

        SectionLabel {
            text: "Workspace Overview"
            textColor: settings.textColor
            textFamily: settings.textFamily
        }

        SettingsRow {
            settings: workspacePage.settings
            iconName: "move"
            title: "Window Drag"
            subtitle: "Allow carrying windows between workspaces"
            resetKeys: ["workspaceWindowDragEnabled"]
            labelWidth: 0
            ToggleSwitch {
                checked: settings.workspaceWindowDragEnabled
                onColor: settings.activeFillColor
                offColor: settings.offFillColor
                knobColor: settings.textColor
                onToggled: function(checked) {
                    settings.workspaceWindowDragSelected(checked);
                }
            }
        }

        SettingsRow {
            settings: workspacePage.settings
            iconName: "arrow-left-right"
            title: "Swap Tiling Windows"
            subtitle: "Use drop target for tiled windows"
            resetKeys: ["workspaceTileSwapEnabled"]
            labelWidth: 0
            ToggleSwitch {
                checked: settings.workspaceTileSwapEnabled
                onColor: settings.activeFillColor
                offColor: settings.offFillColor
                knobColor: settings.textColor
                onToggled: function(checked) {
                    settings.workspaceTileSwapSelected(checked);
                }
            }
        }

        SettingsRow {
            settings: workspacePage.settings
            iconName: "crosshair"
            title: "Swap Target"
            resetKeys: ["tileSwapTargetMode"]
            labelWidth: Tokens.settingsWideLabelWidth
            contentSpacing: Tokens.space3
            SettingsSegmented {
                settings: workspacePage.settings
                options: settings.swapTargetOptions
                current: settings.tileSwapTargetMode
                onSelected: function(value) {
                    settings.tileSwapTargetModeSelected(value);
                }
            }
        }

        SectionLabel {
            text: "Launcher"
            textColor: settings.textColor
            textFamily: settings.textFamily
            topPadding: Tokens.space5 - Tokens.space3
        }

        SettingsRow {
            settings: workspacePage.settings
            iconName: "search"
            title: "Default Tab"
            resetKeys: ["launcherDefaultTab"]
            labelWidth: Tokens.settingsWideLabelWidth
            contentSpacing: Tokens.space3
            SettingsSegmented {
                settings: workspacePage.settings
                options: [
                    { "label": "Apps", "value": 0 },
                    { "label": "Files", "value": 1 }
                ]
                current: settings.launcherDefaultTab
                onSelected: function(value) {
                    settings.launcherDefaultTabSelected(value);
                }
            }
        }
    }
}
