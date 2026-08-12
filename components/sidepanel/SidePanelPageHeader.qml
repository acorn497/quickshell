import QtQuick
import ".."

Item {
    id: pageHeader

    property var panel
    property string iconName: ""
    property string title: ""
    property string subtitle: ""
    property bool showIcon: true

    height: Tokens.pageHeaderHeight

    Row {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.space3

        Rectangle {
            width: pageHeader.showIcon ? Tokens.tileMedium : 0
            height: Tokens.tileMedium
            anchors.verticalCenter: parent.verticalCenter
            visible: pageHeader.showIcon
            radius: Tokens.radiusTile
            color: panel.panelActiveFillColor
            border.color: panel.softBorderColor
            border.width: Tokens.borderThin

            SvgIcon {
                anchors.centerIn: parent
                iconName: pageHeader.iconName
                iconSize: Tokens.iconMedium
                opacity: 0.9
            }
        }

        Column {
            width: parent.width - (pageHeader.showIcon ? Tokens.tileMedium + Tokens.space3 : 0)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.space0

            Text {
                width: parent.width
                text: pageHeader.title
                color: panel.textColor
                font.family: panel.titleFamily
                font.pixelSize: Tokens.textHeading
                font.weight: Tokens.weightTitle
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                text: pageHeader.subtitle
                color: panel.mutedTextColor
                font.family: panel.textFamily
                font.pixelSize: Tokens.textSmall
                font.weight: Tokens.weightBody
                elide: Text.ElideRight
            }
        }
    }
}
