import QtQuick

Item {
    required property var settings
    property var keys: []

    // Keep the function-based default checks bound to each persisted property.
    readonly property var watched: keys.map(k => Preferences[k])

    width: visible ? button.width : 0
    height: button.height
    visible: watched.length === keys.length && keys.some(k => !Preferences.isDefault(k))

    IconButton {
        id: button

        anchors.centerIn: parent
        buttonSize: Tokens.tileSmall - Tokens.space2
        iconName: "rotate-ccw"
        iconSize: Tokens.iconSmall - Tokens.space0
        backgroundColor: "transparent"
        hoverColor: settings.backgroundColorAlt
        pressedColor: settings.backgroundColorAlt
        iconColor: settings.textColor
        borderColor: "transparent"
        hoverBorderWidth: 0
        tooltipText: "Reset to default"
        tooltipBackgroundColor: settings.backgroundColor
        tooltipBorderColor: settings.borderColor
        tooltipTextColor: settings.textColor
        tooltipTextFamily: settings.textFamily
        onClicked: settings.resetSettings(keys)
    }
}
