import QtQuick

Rectangle {
    id: transportButton

    property color textColor
    property color primaryIconColor

    property bool primary: false
    property string iconName: ""

    signal activated

    width: primary ? Tokens.controlMedium : Tokens.controlSmall
    height: width
    radius: width / 2
    opacity: enabled ? 1 : 0.3
    color: primary ? (transportMouse.pressed ? Qt.darker(transportButton.textColor, 1.15) : transportButton.textColor) : Qt.rgba(transportButton.textColor.r, transportButton.textColor.g, transportButton.textColor.b, transportMouse.pressed ? 0.18 : transportMouse.containsMouse ? 0.1 : 0)

    Behavior on color {
        ColorAnimation {
            duration: Tokens.durFast
            easing.type: Tokens.easeStandard
        }
    }

    SvgIcon {
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: transportButton.iconName === "play" ? Tokens.borderThin : 0
        iconName: transportButton.iconName
        iconSize: transportButton.primary ? Tokens.iconMedium : Tokens.iconSmall
        iconColor: transportButton.primary ? transportButton.primaryIconColor : transportButton.textColor
    }

    MouseArea {
        id: transportMouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: transportButton.activated()
    }
}

