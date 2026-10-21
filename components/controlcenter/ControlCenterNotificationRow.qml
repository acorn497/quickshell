import QtQuick
import Qt5Compat.GraphicalEffects
import ".."

Rectangle {
    id: notificationRow

    property var host
    property var groupData
    property var scrollViewport
    // Page-level clock, so ages refresh without a timer per row.
    property real now: Date.now()
    readonly property var notifications: groupData && groupData.notifications ? groupData.notifications : []
    readonly property var primaryNotification: notifications.length > 0 ? notifications[0] : null
    readonly property bool grouped: notifications.length > 1
    readonly property bool expanded: grouped && NotificationService.groupExpanded(groupData.key)
    readonly property bool currentIsCritical: primaryNotification && Number(primaryNotification.urgency) === 2
    readonly property var category: NotificationService.category(primaryNotification)
    readonly property string bodyText: NotificationService.bodyText(primaryNotification)
    readonly property var visibleActions: NotificationService.visibleActions(primaryNotification)

    readonly property string photoSource: imageSource(primaryNotification)

    // Use explicit photo hints: notification.image can also be an app icon.
    function imageSource(notification) {
        if (!notification || NotificationService.contentHidden)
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
                radius: height / 2
                color: Qt.alpha(notificationRow.currentIsCritical ? host.warningColor : host.accentColor, 0.14)
                border.color: host.softBorderColor
                border.width: Tokens.borderThin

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
                anchors.right: timeLabel.left
                anchors.rightMargin: Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                text: notificationRow.groupData ? notificationRow.groupData.appName : "Application"
                color: host.textColor
                font.family: host.textFamily
                font.pixelSize: Tokens.textSmall
                font.weight: Tokens.weightTitle
                elide: Text.ElideRight
            }

            Text {
                id: timeLabel

                anchors.right: groupCount.left
                anchors.rightMargin: Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                text: NotificationService.formatAge(NotificationService.arrivalTime(notificationRow.primaryNotification), notificationRow.now)
                color: host.faintTextColor
                font.family: host.textFamily
                font.pixelSize: Tokens.textCaption
                font.features: { "tnum": 1 }
            }

            // Backs the transparent button so the count reads as a filled pill.
            Rectangle {
                anchors.fill: groupCount
                visible: notificationRow.grouped
                radius: Tokens.radiusChip
                color: notificationRow.expanded ? "transparent" : host.offFillColor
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

        Item {
            width: parent.width
            visible: messageText.implicitHeight > 0 || photoThumb.visible
            height: Math.max(messageText.implicitHeight, photoThumb.visible ? photoThumb.height : 0)

            Column {
                id: messageText

                anchors.left: parent.left
                anchors.right: photoThumb.visible ? photoThumb.left : parent.right
                anchors.rightMargin: photoThumb.visible ? Tokens.space2 : 0
                spacing: Tokens.space1

                Text {
                    width: parent.width
                    // Hidden, the summary is the app name the header above already shows.
                    visible: !NotificationService.contentHidden
                    text: NotificationService.summaryText(notificationRow.primaryNotification)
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
            }

            // clip alone would not round the corners, hence the mask.
            Rectangle {
                id: photoMask

                width: photoThumb.width
                height: photoThumb.height
                radius: Tokens.radiusTile
                visible: false
                layer.enabled: true
            }

            Image {
                id: photoThumb

                anchors.right: parent.right
                width: Tokens.notificationExpandedPreviewSize
                height: Tokens.notificationExpandedPreviewSize
                sourceSize.width: width * 2
                sourceSize.height: height * 2
                visible: notificationRow.photoSource.length > 0
                source: notificationRow.photoSource
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: photoMask
                }
            }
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
                    now: notificationRow.now
                    revealControl: notificationRow.revealControl
                }
            }
        }
    }
}
