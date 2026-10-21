import QtQuick

// Bare icon button for LockNowPlaying: no fill, a faint disc on hover/press.
Rectangle {
    id: button

    property color textColor
    property color mutedTextColor
    // Icons rest muted and come up to full colour while the ribbon is hovered.
    property bool emphasized: false
    property string iconName: ""
    property bool primary: false

    signal activated

    width: primary ? 32 : 30
    height: width
    radius: width / 2
    opacity: enabled ? 1 : 0.3
    color: Qt.rgba(textColor.r, textColor.g, textColor.b, buttonMouse.pressed ? 0.18 : buttonMouse.containsMouse ? 0.1 : 0)

    Behavior on color {
        ColorAnimation {
            duration: Tokens.durFast
            easing.type: Tokens.easeStandard
        }
    }

    SvgIcon {
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: button.iconName === "play" ? Tokens.borderThin : 0
        iconName: button.iconName
        iconSize: button.primary ? 22 : 20
        iconColor: button.primary || button.emphasized ? button.textColor : button.mutedTextColor
    }

    MouseArea {
        id: buttonMouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: button.activated()
    }
}
