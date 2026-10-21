import QtQuick
import Qt5Compat.GraphicalEffects
import ".."

Rectangle {
    id: notificationChild

    property var host
    property var notification
    property string photoSource: ""
    property var revealControl
    property real now: Date.now()
    readonly property string bodyText: NotificationService.bodyText(notification)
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
                anchors.right: childTime.left
                anchors.rightMargin: Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                text: NotificationService.summaryText(notificationChild.notification)
                textFormat: Text.PlainText
                color: host.textColor
                font.family: host.textFamily
                font.pixelSize: Tokens.textSmall
                font.weight: Tokens.weightTitle
                elide: Text.ElideRight
            }

            Text {
                id: childTime

                anchors.right: childDismiss.left
                anchors.rightMargin: Tokens.space1
                anchors.verticalCenter: parent.verticalCenter
                text: NotificationService.formatAge(NotificationService.arrivalTime(notificationChild.notification), notificationChild.now)
                color: host.faintTextColor
                font.family: host.textFamily
                font.pixelSize: Tokens.textCaption
                font.features: { "tnum": 1 }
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

        Item {
            width: parent.width
            visible: childBody.visible || childThumb.visible
            height: Math.max(childBody.implicitHeight, childThumb.visible ? childThumb.height : 0)

            Text {
                id: childBody

                anchors.left: parent.left
                anchors.right: childThumb.visible ? childThumb.left : parent.right
                anchors.rightMargin: childThumb.visible ? Tokens.space2 : 0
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

            // clip alone would not round the corners, hence the mask.
            Rectangle {
                id: childPhotoMask

                width: childThumb.width
                height: childThumb.height
                radius: Tokens.radiusTile
                visible: false
                layer.enabled: true
            }

            Image {
                id: childThumb

                anchors.right: parent.right
                width: Tokens.notificationExpandedPreviewSize
                height: Tokens.notificationExpandedPreviewSize
                sourceSize.width: width * 2
                sourceSize.height: height * 2
                visible: notificationChild.photoSource.length > 0
                source: notificationChild.photoSource
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: childPhotoMask
                }
            }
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
