IconButton {
    id: notificationButton

    buttonSize: Tokens.controlSmall
    iconName: "bell-ring"
    iconSize: Tokens.iconSmall
    iconOpacity: 0.9
    backgroundColor: "transparent"
    hoverColor: "#1A9BEF7D"
    pressedColor: "#249BEF7D"
    borderColor: "#18FFFFFF"
    hoverBorderWidth: Tokens.borderThin
    tooltipText: "Notifications"
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
}
