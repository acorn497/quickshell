import QtQuick
import ".."

Rectangle {
    id: notificationChild

    property var host
    property var notification
    property string photoSource: ""
    property var revealControl
    readonly property string bodyText: notification ? NotificationService.cleanText(notification.body) : ""
    readonly property var visibleActions: NotificationService.visibleActions(notification)

    height: notificationChildContent.implicitHeight + Tokens.padCard * 2
    radius: Tokens.radiusTile
    color: host.panelCardColor
    border.color: host.softBorderColor
    border.width: Tokens.borderThin

    Column {
        id: notificationChildContent

        x: Tokens.padCard
        y: Tokens.padCard
        width: parent.width - Tokens.padCard * 2
        spacing: Tokens.space1

        Item {
            width: parent.width
            height: Tokens.controlSmall

            Text {
                anchors.left: parent.left
                anchors.right: childDismiss.left
                anchors.rightMargin: Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                text: notificationChild.notification ? notificationChild.notification.summary : ""
                textFormat: Text.PlainText
                color: host.textColor
                font.family: host.textFamily
                font.pixelSize: Tokens.textSmall
                font.weight: Tokens.weightTitle
                elide: Text.ElideRight
            }

            ControlCenterSmallButton {
                id: childDismiss

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                host: notificationChild.host
                width: Tokens.controlSmall
                height: Tokens.controlSmall
                iconName: "x"
                outlined: false
                onActiveFocusChanged: { if (activeFocus && notificationChild.revealControl) notificationChild.revealControl(childDismiss); }
                accessibleName: "Dismiss notification"
                onClicked: {
                    if (notificationChild.notification)
                        notificationChild.notification.dismiss();
                }
            }
        }

        Text {
            width: parent.width
            visible: notificationChild.bodyText.length > 0
            text: notificationChild.bodyText
            textFormat: Text.PlainText
            color: host.mutedTextColor
            font.family: host.textFamily
            font.pixelSize: Tokens.textSmall
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        Image {
            width: parent.width
            height: Tokens.notificationExpandedPreviewSize
            visible: notificationChild.photoSource.length > 0
            source: notificationChild.photoSource
            fillMode: Image.PreserveAspectFit
            horizontalAlignment: Image.AlignLeft
            asynchronous: true
        }

        Flow {
            id: childActionFlow

            width: parent.width
            visible: notificationChild.visibleActions.length > 0
            spacing: Tokens.space1

            Repeater {
                model: notificationChild.visibleActions

                ControlCenterSmallButton {
                    id: childActionButton

                    required property var modelData
                    host: notificationChild.host
                    width: Math.min(implicitWidth, childActionFlow.width)
                    label: NotificationService.actionText(modelData)
                    onActiveFocusChanged: { if (activeFocus && notificationChild.revealControl) notificationChild.revealControl(childActionButton); }
                    onClicked: modelData.invoke()
                }
            }
        }
    }
}
