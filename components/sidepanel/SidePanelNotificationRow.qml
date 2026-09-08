import QtQuick
import ".."

Rectangle {
    id: notificationRow

    property var panel
    property var groupData
    readonly property var notifications: groupData && groupData.notifications ? groupData.notifications : []
    readonly property var primaryNotification: notifications.length > 0 ? notifications[0] : null
    readonly property bool grouped: notifications.length > 1
    readonly property bool expanded: grouped && NotificationService.groupExpanded(groupData.key)
    readonly property string bodyText: primaryNotification ? NotificationService.cleanText(primaryNotification.body) : ""
    readonly property var visibleActions: NotificationService.visibleActions(primaryNotification)
    readonly property bool hasActions: visibleActions.length > 0

    height: notificationContent.implicitHeight + Tokens.padRow * 2
    radius: Tokens.radiusRow
    color: panel.panelCardColor
    border.color: panel.softBorderColor
    border.width: Tokens.borderThin
    clip: true

    MouseArea {
        id: notificationMouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: notificationRow.grouped ? Qt.PointingHandCursor : Qt.ArrowCursor
        acceptedButtons: notificationRow.grouped ? Qt.LeftButton : Qt.NoButton
        onClicked: NotificationService.toggleGroup(notificationRow.groupData.key)
    }

    Column {
        id: notificationContent

        anchors.fill: parent
        anchors.margins: Tokens.padRow
        spacing: Tokens.space1

        Row {
            width: parent.width
            height: Tokens.tileSmall
            spacing: Tokens.space2

            Rectangle {
                width: Tokens.tileSmall
                height: Tokens.tileSmall
                radius: Tokens.radiusTile
                color: panel.panelActiveFillColor

                SvgIcon {
                    anchors.centerIn: parent
                    iconName: "bell"
                    iconSize: Tokens.iconMedium
                    opacity: 0.8
                }
            }

            Text {
                width: Math.max(0, parent.width - Tokens.tileSmall - parent.spacing - (notificationRow.grouped ? notificationCount.width + parent.spacing : 0) - (notificationDismiss.visible ? notificationDismiss.buttonSize + parent.spacing : 0))
                anchors.verticalCenter: parent.verticalCenter
                text: primaryNotification ? primaryNotification.summary : "Notification"
                color: panel.textColor
                font.family: panel.textFamily
                font.pixelSize: Tokens.textBody
                font.weight: Tokens.weightEmphasis
                elide: Text.ElideRight
            }

            Rectangle {
                id: notificationCount

                width: notificationRow.grouped ? Math.max(24, countText.implicitWidth + Tokens.space3) : 0
                height: 20
                anchors.verticalCenter: parent.verticalCenter
                visible: notificationRow.grouped
                radius: Tokens.radiusChip
                color: panel.panelMutedCardColor
                border.color: panel.softBorderColor
                border.width: Tokens.borderThin

                Text {
                    id: countText

                    anchors.centerIn: parent
                    text: notificationRow.notifications.length
                    color: panel.textColor
                    font.family: panel.textFamily
                    font.pixelSize: Tokens.textCaption
                    font.weight: Tokens.weightEmphasis
                }
            }

            IconButton {
                id: notificationDismiss

                anchors.verticalCenter: parent.verticalCenter
                buttonSize: Tokens.controlSmall
                cornerRadius: Tokens.radiusChip
                iconName: "x"
                iconSize: Tokens.iconSmall
                backgroundColor: "transparent"
                hoverColor: panel.panelMutedCardColor
                pressedColor: panel.panelBackgroundAltColor
                borderColor: "transparent"
                tooltipText: "Dismiss"
                tooltipDirection: "left"
                tooltipBackgroundColor: panel.panelBackgroundColor
                tooltipBorderColor: panel.borderColor
                tooltipTextColor: panel.textColor
                tooltipTextFamily: panel.textFamily
                visible: true
                onClicked: {
                    for (let i = 0; i < notificationRow.notifications.length; i++)
                        notificationRow.notifications[i].dismiss();
                }
            }
        }

        Text {
            width: parent.width
            height: 15
            text: notificationRow.groupData ? notificationRow.groupData.appName + (notificationRow.grouped ? " · " + notificationRow.notifications.length + " notifications" : "") : "Application"
            color: panel.mutedTextColor
            font.family: panel.textFamily
            font.pixelSize: Tokens.textCaption
            font.weight: Tokens.weightBody
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
        }

        Text {
            width: parent.width
            height: notificationRow.bodyText.length > 0 ? Math.min(86, implicitHeight) : 0
            visible: notificationRow.bodyText.length > 0
            text: notificationRow.bodyText
            textFormat: Text.PlainText
            color: panel.mutedTextColor
            font.family: panel.textFamily
            font.pixelSize: Tokens.textSmall
            font.weight: Tokens.weightBody
            wrapMode: Text.WordWrap
            maximumLineCount: 4
            elide: Text.ElideRight
            clip: true
        }

        Flow {
            id: actionFlow

            width: parent.width
            height: notificationRow.hasActions ? implicitHeight : 0
            visible: notificationRow.hasActions
            spacing: Tokens.space1

            Repeater {
                model: notificationRow.visibleActions

                Rectangle {
                    width: Math.min(actionText.implicitWidth + Tokens.space5, actionFlow.width)
                    height: 22
                    radius: Tokens.radiusChip
                    color: actionMouse.pressed ? panel.panelBackgroundAltColor : actionMouse.containsMouse ? panel.panelCardColor : panel.panelMutedCardColor
                    border.color: actionMouse.containsMouse ? panel.panelActiveBorderColor : panel.softBorderColor
                    border.width: Tokens.borderThin

                    Text {
                        id: actionText

                        anchors.centerIn: parent
                        width: Math.max(0, parent.width - Tokens.space3)
                        text: NotificationService.actionText(modelData)
                        color: panel.textColor
                        font.family: panel.textFamily
                        font.pixelSize: Tokens.textCaption
                        font.weight: Tokens.weightEmphasis
                        elide: Text.ElideRight
                        horizontalAlignment: Text.AlignHCenter
                    }

                    MouseArea {
                        id: actionMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: modelData.invoke()
                    }
                }
            }
        }

        Column {
            id: expandedList

            width: parent.width
            spacing: Tokens.space1
            visible: notificationRow.expanded

            Repeater {
                model: notificationRow.expanded ? notificationRow.notifications : []

                SidePanelNotificationChildRow {
                    width: expandedList.width
                    panel: notificationRow.panel
                    notification: modelData
                }
            }
        }
    }

    Behavior on height {
        NumberAnimation {
            duration: 150
            easing.type: Easing.OutCubic
        }
    }
}
