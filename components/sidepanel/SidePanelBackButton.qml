import QtQuick
import ".."

Rectangle {
    id: backButton

    property var panel

    signal clicked()

    height: Tokens.backButtonHeight
    radius: Tokens.radiusTile
    color: backMouse.pressed ? panel.panelBackgroundAltColor : backMouse.containsMouse ? panel.panelCardColor : panel.panelMutedCardColor
    border.color: backMouse.containsMouse ? panel.panelActiveBorderColor : panel.softBorderColor
    border.width: Tokens.borderThin

    Row {
        anchors.centerIn: parent
        spacing: Tokens.space2

        SvgIcon {
            iconName: "arrow-left"
            iconSize: Tokens.iconMedium
            opacity: 0.86
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "Back to menu"
            color: panel.textColor
            font.family: panel.textFamily
            font.pixelSize: Tokens.textSmall
            font.weight: Tokens.weightEmphasis
        }
    }

    MouseArea {
        id: backMouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: backButton.clicked()
    }
}
