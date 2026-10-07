import QtQuick
import ".."

Item {
    id: pageHeader

    property var host
    property string title: ""
    property string countText: ""
    default property alias actions: actionRow.data

    height: Tokens.pageHeaderHeight

    Item {
        anchors.left: parent.left
        anchors.leftMargin: Tokens.padCard
        anchors.right: actionRow.left
        anchors.rightMargin: Tokens.space3
        anchors.verticalCenter: parent.verticalCenter
        height: Tokens.tileSmall

        Text {
            id: titleText

            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, parent.width - (countBadge.visible ? countBadge.width + Tokens.space2 : 0))
            text: pageHeader.title
            color: pageHeader.host.textColor
            font.family: pageHeader.host.titleFamily
            font.pixelSize: Tokens.textTitle
            font.weight: Tokens.weightTitle
            elide: Text.ElideRight
        }

        Rectangle {
            id: countBadge

            anchors.left: titleText.right
            anchors.leftMargin: Tokens.space2
            anchors.verticalCenter: parent.verticalCenter
            width: countLabel.implicitWidth + Tokens.space2 * 2
            height: Tokens.space5
            visible: pageHeader.countText.length > 0
            radius: Tokens.radiusChip
            color: pageHeader.host.panelMutedCardColor
            border.color: pageHeader.host.softBorderColor
            border.width: Tokens.borderThin

            Text {
                id: countLabel

                anchors.centerIn: parent
                text: pageHeader.countText
                color: pageHeader.host.mutedTextColor
                font.family: pageHeader.host.monoFamily
                font.pixelSize: Tokens.textCaption
                font.features: { "tnum": 1 }
            }
        }
    }

    Row {
        id: actionRow

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.space2
    }
}
