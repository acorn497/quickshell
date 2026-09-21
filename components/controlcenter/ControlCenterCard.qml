import QtQuick
import ".."

SettingsCard {
    id: card

    property var host

    cardRadius: Tokens.radiusCard
    fillColor: host ? host.panelCardColor : "#2F596351"
    strokeColor: host ? host.softBorderColor : "#24FFFFFF"
    strokeWidth: Tokens.borderThin
}
