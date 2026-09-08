import QtQuick

// Compact VPN status chip: shield glyph + "VPN" label inside a rounded
// pill, tinted the same way the toggle-row icon badges tint "this is on"
// (rgba(stateColor, 0.24) fill, a touch stronger on the hairline border).
// Sized/cornered like those 28px badges (Tokens.tileSmall / radiusTile) and
// paired with BatteryGauge's identical shell, so the two read as one
// family. The chip only ever renders in its "on" tint because it collapses
// to nothing when inactive - there is no "off" state to distinguish, so
// textColor/mutedTextColor exist for API symmetry with BatteryGauge/theme
// wiring but aren't drawn from. Pure presentation - `active`/`stateColor`
// are injected.
Item {
    id: vpnBadge

    property bool active: false
    property color stateColor: "#9BCF81"
    property color mutedTextColor: "#A7B49F"
    property color textColor: "#E7ECD8"
    property string textFamily: "SF Pro Text"

    // Not a Tokens.* value: tuned specifically to keep this chip under the
    // 58px width budget while still giving the shield icon and label room
    // to breathe.
    readonly property int chipPadding: 6

    // Inactive VPN takes no space at all - the row anchors the badge left
    // and BatteryGauge right independently, so this just leaves empty room.
    visible: active
    width: active ? chipContent.implicitWidth + chipPadding * 2 : 0
    height: Tokens.tileSmall

    Rectangle {
        id: chip

        anchors.fill: parent
        radius: Tokens.radiusTile
        color: Qt.rgba(vpnBadge.stateColor.r, vpnBadge.stateColor.g, vpnBadge.stateColor.b, 0.24)
        border.width: Tokens.borderThin
        border.color: Qt.rgba(vpnBadge.stateColor.r, vpnBadge.stateColor.g, vpnBadge.stateColor.b, 0.4)

        Behavior on color {
            ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        }

        Behavior on border.color {
            ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
        }

        Row {
            id: chipContent
            anchors.centerIn: parent
            spacing: Tokens.space1

            SvgIcon {
                iconName: "shield-check"
                iconSize: Tokens.iconSmall
                iconColor: vpnBadge.stateColor
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "VPN"
                color: vpnBadge.stateColor
                font.family: vpnBadge.textFamily
                font.weight: Tokens.weightEmphasis
                font.pixelSize: Tokens.textCaption
            }
        }
    }
}
