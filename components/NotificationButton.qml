import QtQuick

IconButton {
    id: notificationButton

    buttonSize: Tokens.controlSmall
    iconName: "bell-ring"
    iconSize: Tokens.iconSmall
    iconOpacity: 0.9
    property color accentColor: "#9BEF7D"
    property color textColor: "#FFFFFF"
    backgroundColor: "transparent"
    hoverColor: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.10)
    pressedColor: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.14)
    borderColor: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.09)
    hoverBorderWidth: Tokens.borderThin
    tooltipText: "Notifications"
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
}
