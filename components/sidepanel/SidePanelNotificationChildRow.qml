import QtQuick
import ".."

Rectangle {
    id: notificationChild

    property var panel
    property var notification
    readonly property string bodyText: notification ? NotificationService.cleanText(notification.body) : ""
    readonly property var visibleActions: NotificationService.visibleActions(notification)
    readonly property bool hasActions: visibleActions.length > 0

    height: notificationChildContent.implicitHeight + Tokens.padRow * 2
    radius: Tokens.radiusRow
    color: panel.panelMutedCardColor
    border.color: panel.softBorderColor
    border.width: Tokens.borderThin
    clip: true

    Column {
        id: notificationChildContent

        anchors.fill: parent
        anchors.margins: Tokens.padRow
        spacing: Tokens.space1

        Row {
            width: parent.width
            height: Tokens.controlSmall
            spacing: Tokens.space2

            Text {
                width: parent.width - (childDismiss.visible ? childDismiss.buttonSize + parent.spacing : 0)
                text: notificationChild.notification ? notificationChild.notification.summary : "Notification"
                color: panel.textColor
                font.family: panel.textFamily
                font.pixelSize: Tokens.textBody
                font.weight: Tokens.weightEmphasis
                elide: Text.ElideRight
                anchors.verticalCenter: parent.verticalCenter
            }

            IconButton {
                id: childDismiss

                anchors.verticalCenter: parent.verticalCenter
                buttonSize: Tokens.controlSmall
                cornerRadius: Tokens.radiusChip
                iconName: "x"
                iconSize: Tokens.iconSmall
                backgroundColor: "transparent"
                hoverColor: panel.panelCardColor
                pressedColor: panel.panelBackgroundAltColor
                borderColor: "transparent"
                tooltipText: "Dismiss"
                tooltipDirection: "left"
                tooltipBackgroundColor: panel.panelBackgroundColor
                tooltipBorderColor: panel.borderColor
                tooltipTextColor: panel.textColor
                tooltipTextFamily: panel.textFamily
                visible: childMouse.containsMouse
                onClicked: {
                    if (notificationChild.notification)
                        notificationChild.notification.dismiss();
                }
            }
        }

        Text {
            width: parent.width
            height: notificationChild.bodyText.length > 0 ? Math.min(72, implicitHeight) : 0
            visible: notificationChild.bodyText.length > 0
            text: notificationChild.bodyText
            textFormat: Text.PlainText
            color: panel.mutedTextColor
            font.family: panel.textFamily
            font.pixelSize: Tokens.textCaption
            font.weight: Tokens.weightBody
            wrapMode: Text.WordWrap
            maximumLineCount: 4
            elide: Text.ElideRight
            clip: true
        }

        Flow {
            id: childActionFlow

            width: parent.width
            height: notificationChild.hasActions ? implicitHeight : 0
            visible: notificationChild.hasActions
            spacing: Tokens.space1

            Repeater {
                model: notificationChild.visibleActions

                Rectangle {
                    width: Math.min(childActionText.implicitWidth + Tokens.space4, childActionFlow.width)
                    height: 20
                    radius: Tokens.radiusChip
                    color: childActionMouse.pressed ? panel.panelBackgroundAltColor : childActionMouse.containsMouse ? panel.panelMutedCardColor : panel.panelCardColor
                    border.color: childActionMouse.containsMouse ? panel.panelActiveBorderColor : panel.softBorderColor
                    border.width: Tokens.borderThin

                    Text {
                        id: childActionText

                        anchors.centerIn: parent
                        width: Math.max(0, parent.width - Tokens.space2)
                        text: NotificationService.actionText(modelData)
                        color: panel.textColor
                        font.family: panel.textFamily
                        font.pixelSize: Tokens.textCaption
                        font.weight: Tokens.weightEmphasis
                        elide: Text.ElideRight
                        horizontalAlignment: Text.AlignHCenter
                    }

                    MouseArea {
                        id: childActionMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: modelData.invoke()
                    }
                }
            }
        }
    }

    MouseArea {
        id: childMouse

        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
    }
}
