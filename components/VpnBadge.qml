import QtQuick

// Compact VPN status chip: shield glyph + "VPN" label inside a rounded
// pill, tinted the same way the toggle-row icon badges tint "this is on"
// (rgba(stateColor, 0.24) fill, a touch stronger on the hairline border).
// Sized/cornered like those 28px badges (Tokens.tileSmall / radiusTile) and
// paired with BatteryGauge's identical shell, so the two read as one family.
// It normally collapses when inactive, while the control center opts into a
// muted OFF state so an unprotected connection is explicit. Pure
// presentation - `active`/`stateColor` are injected.
Item {
    id: vpnBadge

    property bool active: false
    // The expanded control center keeps this visible while disconnected so
    // the status row has a stable place and makes the absence of a VPN clear.
    property bool showInactive: false
    property color accentColor: "#9BCF81"
    property color stateColor: accentColor
    property color mutedTextColor: "#A7B49F"
    property color textColor: "#E7ECD8"
    property string textFamily: "SF Pro Text"
    property color backgroundColor: "#F0333F36"
    property color tooltipBackgroundColor: backgroundColor
    property color tooltipBorderColor: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.26)

    // Not a Tokens.* value: tuned specifically to keep this chip under the
    // 58px width budget while still giving the shield icon and label room
    // to breathe.
    readonly property int chipPadding: 6
    readonly property bool shown: active || showInactive
    readonly property color displayColor: active ? stateColor : mutedTextColor
    readonly property string label: active ? "VPN ON" : "VPN OFF"

    // Callers that do not opt into the inactive state retain the compact
    // disappearing behavior used by small status surfaces.
    visible: shown
    width: shown ? chipContent.implicitWidth + chipPadding * 2 : 0
    height: Tokens.tileSmall

    Rectangle {
        id: chip

        anchors.fill: parent
        radius: Tokens.radiusTile
        color: active
               ? Qt.rgba(vpnBadge.stateColor.r, vpnBadge.stateColor.g, vpnBadge.stateColor.b, 0.24)
               : Qt.rgba(vpnBadge.mutedTextColor.r, vpnBadge.mutedTextColor.g, vpnBadge.mutedTextColor.b, 0.10)
        border.width: Tokens.borderThin
        border.color: active
                      ? Qt.rgba(vpnBadge.stateColor.r, vpnBadge.stateColor.g, vpnBadge.stateColor.b, 0.4)
                      : Qt.rgba(vpnBadge.mutedTextColor.r, vpnBadge.mutedTextColor.g, vpnBadge.mutedTextColor.b, 0.22)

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
                iconColor: vpnBadge.displayColor
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: vpnBadge.label
                color: vpnBadge.displayColor
                font.family: vpnBadge.textFamily
                font.weight: Tokens.weightEmphasis
                font.pixelSize: Tokens.textCaption
            }
        }
    }

    HoverHandler {
        id: vpnHover

        enabled: vpnBadge.shown
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    }

    MinimalTooltip {
        parent: vpnBadge
        visible: vpnHover.hovered && vpnBadge.shown
        text: vpnBadge.active ? "VPN connected · Protected traffic" : "VPN disconnected · Traffic is not protected"
        backgroundColor: vpnBadge.tooltipBackgroundColor
        borderColor: vpnBadge.tooltipBorderColor
        textColor: vpnBadge.textColor
        textFamily: vpnBadge.textFamily
    }
}
