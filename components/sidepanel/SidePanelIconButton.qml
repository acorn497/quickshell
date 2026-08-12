import ".."

IconButton {
    id: iconButton

    property var panel

    buttonSize: Tokens.controlMedium
    cornerRadius: Tokens.radiusTile
    iconSize: Tokens.iconMedium
    backgroundColor: panel.panelMutedCardColor
    hoverColor: panel.panelCardColor
    pressedColor: panel.panelBackgroundAltColor
    borderColor: panel.softBorderColor
    hoverBorderWidth: Tokens.borderThin
    tooltipBackgroundColor: panel.panelBackgroundColor
    tooltipBorderColor: panel.borderColor
    tooltipTextColor: panel.textColor
    tooltipTextFamily: panel.textFamily
}
