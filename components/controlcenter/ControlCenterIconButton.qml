import ".."

IconButton {
    id: iconButton

    property var host

    buttonSize: Tokens.controlMedium
    cornerRadius: Tokens.radiusTile
    iconSize: Tokens.iconMedium
    backgroundColor: host.panelMutedCardColor
    hoverColor: host.panelCardColor
    pressedColor: host.panelBackgroundAltColor
    borderColor: host.softBorderColor
    hoverBorderWidth: Tokens.borderThin
    tooltipBackgroundColor: host.panelBackgroundColor
    tooltipBorderColor: host.borderColor
    tooltipTextColor: host.textColor
    tooltipTextFamily: host.textFamily
}
