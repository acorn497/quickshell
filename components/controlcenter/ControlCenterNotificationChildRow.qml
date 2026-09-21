import QtQuick
import ".."

Rectangle {
    id: notificationChild

    property var host
    property var notification
    readonly property string bodyText: notification ? NotificationService.cleanText(notification.body) : ""
    readonly property var visibleActions: NotificationService.visibleActions(notification)
    readonly property bool hasActions: visibleActions.length > 0

    height: notificationChildContent.implicitHeight + Tokens.padCard * 2
    radius: Tokens.radiusRow
    color: host.panelMutedCardColor
    border.color: host.softBorderColor
    border.width: Tokens.borderThin
    clip: true

    Column {
        id: notificationChildContent

        anchors.fill: parent
        anchors.margins: Tokens.padCard
        spacing: Tokens.space1

        Row {
            width: parent.width
            height: Tokens.controlSmall
            spacing: Tokens.space2

            Text {
                width: parent.width - childDismiss.buttonSize - parent.spacing
                text: notificationChild.notification ? notificationChild.notification.summary : "Notification"
                color: host.textColor
                font.family: host.textFamily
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
                hoverColor: host.panelCardColor
                pressedColor: host.panelBackgroundAltColor
                borderColor: "transparent"
                tooltipText: "Dismiss"
                tooltipDirection: "left"
                tooltipBackgroundColor: host.panelBackgroundColor
                tooltipBorderColor: host.borderColor
                tooltipTextColor: host.textColor
                tooltipTextFamily: host.textFamily
                opacity: childMouse.containsMouse || childDismiss.hovered ? 1 : 0
                enabled: true
                visible: true
                onClicked: {
                    if (notificationChild.notification)
                        notificationChild.notification.dismiss();
                }
            }
        }

        Text {
            width: parent.width
            height: notificationChild.bodyText.length > 0 ? Math.min(36, implicitHeight) : 0
            visible: notificationChild.bodyText.length > 0
            text: notificationChild.bodyText
            textFormat: Text.PlainText
            color: host.mutedTextColor
            font.family: host.textFamily
            font.pixelSize: Tokens.textCaption
            font.weight: Tokens.weightBody
            wrapMode: Text.WordWrap
            maximumLineCount: 2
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
                    radius: height / 2
                    color: childActionMouse.pressed ? host.panelBackgroundAltColor : childActionMouse.containsMouse ? host.panelMutedCardColor : host.panelCardColor
                    border.color: childActionMouse.containsMouse ? host.panelActiveBorderColor : host.softBorderColor
                    border.width: Tokens.borderThin

                    Behavior on color {
                        ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
                    }

                    Behavior on border.color {
                        ColorAnimation { duration: Tokens.durFast; easing.type: Tokens.easeStandard }
                    }

                    Text {
                        id: childActionText

                        anchors.centerIn: parent
                        width: Math.max(0, parent.width - Tokens.space2)
                        text: NotificationService.actionText(modelData)
                        color: host.textColor
                        font.family: host.textFamily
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
