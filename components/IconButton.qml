import QtQuick

Rectangle {
    id: iconButton

    property string iconName: ""
    property int iconSize: Tokens.iconSmall
    property int buttonSize: Tokens.tileSmall
    property bool selected: false
    property real cornerRadius: height / 2
    property real iconOpacity: selected ? 1 : mouseArea.pressed ? 0.86 : mouseArea.containsMouse ? 1 : 0.72
    property color backgroundColor: "transparent"
    property color hoverColor: "#3C3D4739"
    property color pressedColor: hoverColor
    property color selectedColor: hoverColor
    property color borderColor: "#18FFFFFF"
    property color selectedBorderColor: borderColor
    property int hoverBorderWidth: 0
    property int selectedBorderWidth: hoverBorderWidth
    property color iconColor: "#E7ECD8"
    property color selectedIconColor: iconColor
    readonly property bool hovered: mouseArea.containsMouse
    property string tooltipText: ""
    property string tooltipDirection: "bottom"
    property color tooltipBackgroundColor: "#F0333F36"
    property color tooltipBorderColor: "#42FFFFFF"
    property color tooltipTextColor: "#F4FAEE"
    property string tooltipTextFamily: "SF Pro Text"

    signal clicked()

    width: buttonSize
    height: buttonSize
    radius: cornerRadius
    color: selected ? selectedColor : mouseArea.pressed ? pressedColor : mouseArea.containsMouse ? hoverColor : backgroundColor
    border.width: selected ? selectedBorderWidth : mouseArea.containsMouse ? hoverBorderWidth : 0
    border.color: selected ? selectedBorderColor : borderColor

    SvgIcon {
        anchors.centerIn: parent
        iconName: iconButton.iconName
        iconSize: iconButton.iconSize
        iconColor: iconButton.selected ? iconButton.selectedIconColor : iconButton.iconColor
        opacity: iconButton.iconOpacity
    }

    MinimalTooltip {
        parent: iconButton
        visible: mouseArea.containsMouse && iconButton.tooltipText.length > 0
        text: iconButton.tooltipText
        direction: iconButton.tooltipDirection
        backgroundColor: iconButton.tooltipBackgroundColor
        borderColor: iconButton.tooltipBorderColor
        textColor: iconButton.tooltipTextColor
        textFamily: iconButton.tooltipTextFamily
    }

    MouseArea {
        id: mouseArea

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: iconButton.clicked()
    }

    Behavior on color {
        ColorAnimation {
            duration: 120
            easing.type: Easing.OutCubic
        }

    }

}
