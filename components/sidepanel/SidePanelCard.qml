import QtQuick
import ".."

SettingsCard {
    id: card

    property var panel

    cardRadius: Tokens.radiusCard
    fillColor: panel ? panel.panelCardColor : "#2F596351"
    strokeColor: panel ? panel.softBorderColor : "#24FFFFFF"
    strokeWidth: Tokens.borderThin
}
