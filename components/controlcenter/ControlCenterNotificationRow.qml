import QtQuick
import ".."

Rectangle {
    id: notificationRow

    property var host
    property var groupData
    property var scrollViewport
    readonly property var notifications: groupData && groupData.notifications ? groupData.notifications : []
    readonly property var primaryNotification: notifications.length > 0 ? notifications[0] : null
    readonly property bool grouped: notifications.length > 1
    readonly property bool expanded: grouped && NotificationService.groupExpanded(groupData.key)
    readonly property bool currentIsCritical: primaryNotification && Number(primaryNotification.urgency) === 2
    readonly property var category: NotificationService.category(primaryNotification)
    readonly property string bodyText: primaryNotification ? NotificationService.cleanText(primaryNotification.body) : ""
    readonly property var visibleActions: NotificationService.visibleActions(primaryNotification)

    readonly property string photoSource: imageSource(primaryNotification)

    // Use explicit photo hints: notification.image can also be an app icon.
    function imageSource(notification) {
        if (!notification)
            return "";
        const hints = notification.hints || {};
        const raw = hints["image-path"] || hints["image_path"];
        const path = typeof raw === "string" ? raw.trim() : "";
        if (path.startsWith("/"))
            return "file://" + path.split("/").map(encodeURIComponent).join("/");
        if (/^[a-z][a-z0-9+.-]*:/i.test(path))
            return path;
        return hints["image-data"] || hints["image_data"] || hints["icon_data"] ? notification.image : "";
    }

    // Tab navigation must reveal controls below the scroll viewport too.
    function revealControl(control) {
        if (!scrollViewport)
            return;
        const position = scrollViewport.contentItem.mapFromItem(control, 0, 0);
        scrollViewport.contentY = Math.max(0, Math.min(scrollViewport.contentHeight - scrollViewport.height,
            Math.max(position.y + control.height - scrollViewport.height, Math.min(scrollViewport.contentY, position.y))));
    }

    height: notificationContent.implicitHeight + Tokens.padCard * 2
    radius: Tokens.radiusRow
    color: host.panelMutedCardColor
    border.color: currentIsCritical ? host.warningColor : host.softBorderColor
    border.width: Tokens.borderThin

    Column {
        id: notificationContent

        x: Tokens.padCard
        y: Tokens.padCard
        width: parent.width - Tokens.padCard * 2
        spacing: Tokens.space1

        Item {
            width: parent.width
            height: Tokens.tileSmall

            Rectangle {
                id: notificationBadge

                width: Tokens.tileSmall
                height: Tokens.tileSmall
                radius: Tokens.radiusTile
                color: host.offFillColor

                NotificationAppIcon {
                    anchors.centerIn: parent
                    appIcon: notificationRow.primaryNotification ? notificationRow.primaryNotification.appIcon : ""
                    fallbackIcon: notificationRow.category.icon
                    iconSize: Tokens.iconMedium
                    fallbackColor: notificationRow.currentIsCritical ? host.warningColor : host.mutedTextColor
                }
            }

            Text {
                anchors.left: notificationBadge.right
                anchors.leftMargin: Tokens.space2
                anchors.right: groupCount.left
                anchors.rightMargin: Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                text: notificationRow.groupData ? notificationRow.groupData.appName : "Application"
                color: host.textColor
                font.family: host.textFamily
                font.pixelSize: Tokens.textSmall
                font.weight: Tokens.weightTitle
                elide: Text.ElideRight
            }

            ControlCenterSmallButton {
                id: groupCount

                anchors.right: notificationDismiss.left
                anchors.rightMargin: Tokens.space1
                anchors.verticalCenter: parent.verticalCenter
                host: notificationRow.host
                width: notificationRow.grouped ? implicitWidth : 0
                visible: notificationRow.grouped
                label: String(notificationRow.notifications.length).padStart(2, "0")
                iconName: notificationRow.expanded ? "chevron-up" : "chevron-down"
                monospace: true
                outlined: false
                selected: notificationRow.expanded
                onActiveFocusChanged: { if (activeFocus) notificationRow.revealControl(groupCount); }
                accessibleName: (notificationRow.expanded ? "Collapse " : "Expand ") + label + " notifications"
                onClicked: NotificationService.toggleGroup(notificationRow.groupData.key)
            }

            ControlCenterSmallButton {
                id: notificationDismiss

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                host: notificationRow.host
                width: Tokens.controlSmall
                height: Tokens.controlSmall
                iconName: "x"
                outlined: false
                onActiveFocusChanged: { if (activeFocus) notificationRow.revealControl(notificationDismiss); }
                accessibleName: "Dismiss " + (notificationRow.groupData ? notificationRow.groupData.appName : "notification")
                onClicked: {
                    const list = notificationRow.notifications.slice();
                    for (let i = 0; i < list.length; i++)
                        list[i].dismiss();
                }
            }
        }

        Text {
            width: parent.width
            text: notificationRow.primaryNotification ? notificationRow.primaryNotification.summary : ""
            textFormat: Text.PlainText
            color: host.textColor
            font.family: host.textFamily
            font.pixelSize: Tokens.textSmall
            font.weight: Tokens.weightTitle
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            visible: notificationRow.bodyText.length > 0
            text: notificationRow.bodyText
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
            visible: notificationRow.photoSource.length > 0
            source: notificationRow.photoSource
            fillMode: Image.PreserveAspectFit
            horizontalAlignment: Image.AlignLeft
            asynchronous: true
        }

        Flow {
            id: actionFlow

            width: parent.width
            visible: notificationRow.visibleActions.length > 0
            spacing: Tokens.space1

            Repeater {
                model: notificationRow.visibleActions

                ControlCenterSmallButton {
                    id: actionButton

                    required property var modelData
                    host: notificationRow.host
                    width: Math.min(implicitWidth, actionFlow.width)
                    label: NotificationService.actionText(modelData)
                    onActiveFocusChanged: { if (activeFocus) notificationRow.revealControl(actionButton); }
                    onClicked: modelData.invoke()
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

                ControlCenterNotificationChildRow {
                    required property var modelData
                    width: expandedList.width
                    host: notificationRow.host
                    notification: modelData
                    photoSource: notificationRow.imageSource(modelData)
                    revealControl: notificationRow.revealControl
                }
            }
        }
    }
}
